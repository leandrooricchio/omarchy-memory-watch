"""Tests for bin/memory-watch-ctl against a fake /proc.

Run with: python3 -m unittest discover tests
"""

import importlib.machinery
import importlib.util
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
CTL = os.path.join(HERE, "..", "bin", "memory-watch-ctl")

PAGE_KB = os.sysconf("SC_PAGE_SIZE") // 1024
CLK = os.sysconf("SC_CLK_TCK")


def load_ctl():
    loader = importlib.machinery.SourceFileLoader("memory_watch_ctl", CTL)
    spec = importlib.util.spec_from_loader("memory_watch_ctl", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


class FakeProc:
    def __init__(self, root):
        self.root = root

    def add(self, pid, comm, ppid, ticks=0, start=1000, private_pages=100, shared_pages=10,
            cmdline=None, kthread=False):
        d = os.path.join(self.root, str(pid))
        os.makedirs(d, exist_ok=True)
        flags = 0x00200000 if kthread else 0
        # pid (comm) state ppid pgrp session tty tpgid flags minflt cminflt
        # majflt cmajflt utime stime cutime cstime prio nice threads itreal
        # starttime vsize rss ...
        fields = ["S", ppid, pid, pid, 0, -1, flags, 0, 0, 0, 0, ticks, 0, 0, 0, 20, 0, 1, 0,
                  start, 0, 0]
        with open(os.path.join(d, "stat"), "w") as f:
            f.write(f"{pid} ({comm}) " + " ".join(str(x) for x in fields) + "\n")
        resident = private_pages + shared_pages
        with open(os.path.join(d, "statm"), "w") as f:
            f.write(f"{resident * 2} {resident} {shared_pages} 1 0 1 0\n")
        with open(os.path.join(d, "cmdline"), "wb") as f:
            f.write((cmdline if cmdline is not None else comm).replace(" ", "\0").encode() + b"\0")

    def remove(self, pid):
        shutil.rmtree(os.path.join(self.root, str(pid)))


class CtlTestCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="memory-watch-test-")
        self.proc_root = os.path.join(self.tmp, "proc")
        self.state = os.path.join(self.tmp, "state")
        os.makedirs(self.proc_root)
        self.env = mock.patch.dict(os.environ, {
            "PROC_ROOT": self.proc_root,
            "MEMORY_WATCH_STATE_DIR": self.state,
        })
        self.env.start()
        self.ctl = load_ctl()
        self.fake = FakeProc(self.proc_root)
        self.now = 1000.0
        self.clock = mock.patch.object(self.ctl.time, "monotonic", lambda: self.now)
        self.clock.start()
        # The helper's own parent chain is looked up by pid; keep it outside
        # the fake tree unless a test puts it there.
        self.ppid = mock.patch.object(self.ctl.os, "getppid", lambda: 99999)
        self.ppid.start()
        # main() renices itself and raises its OOM score; keep that off the
        # test runner.
        self.gentle = mock.patch.object(self.ctl, "be_gentle", lambda: None)
        self.gentle.start()

    def tearDown(self):
        self.gentle.stop()
        self.ppid.stop()
        self.clock.stop()
        self.env.stop()
        shutil.rmtree(self.tmp)

    def run_ctl(self, *args):
        buf = io.BytesIO()
        fake_stdout = mock.Mock()
        fake_stdout.buffer = buf
        code = 0
        with mock.patch.object(self.ctl.sys, "stdout", fake_stdout):
            try:
                self.ctl.main(["memory-watch-ctl"] + list(args))
            except SystemExit as e:
                code = e.code
        return code, json.loads(buf.getvalue().decode())

    def stats(self, *args):
        code, out = self.run_ctl("stats", *args)
        self.assertEqual(code, 0)
        return out


class TestParsing(CtlTestCase):
    def test_comm_with_spaces_and_parens(self):
        st = self.ctl.parse_stat("42 (Web (Content) x) S 1 42 42 0 -1 0 0 0 0 0 7 3 0 0 20 0 1 0 555 0 0")
        self.assertEqual(st[0], "Web (Content) x")
        self.assertEqual(st[1], 1)
        self.assertEqual(st[2], 10)
        self.assertEqual(st[3], 555)
        self.assertFalse(st[4])

    def test_statm_private_is_resident_minus_shared(self):
        self.assertEqual(self.ctl.parse_statm("500 300 120 1 0 1 0"), 180)
        self.assertIsNone(self.ctl.parse_statm("garbage"))

    def test_json_encoder_escapes(self):
        s = self.ctl.to_json({"a": 'q"\\\n\x00 ', "b": [1, 2.5, True, None], "c": float("nan")})
        self.assertEqual(json.loads(s), {"a": 'q"\\\n\x00 ', "b": [1, 2.5, True, None], "c": None})
        self.assertNotIn(" ", s)

    def test_plain_strips_controls_and_bounds(self):
        self.assertEqual(self.ctl.plain("a\x1b[31mb\nc", 50), "a [31mb c")
        self.assertEqual(len(self.ctl.plain("x" * 500, 80)), 80)


class TestStats(CtlTestCase):
    def test_kernel_threads_and_self_are_skipped(self):
        self.fake.add(2, "kthreadd", 0, kthread=True)
        self.fake.add(10, "bash", 1)
        out = self.stats()
        self.assertEqual(out["processCount"], 1)

    def test_apps_own_their_children(self):
        self.fake.add(100, "chromium", 1, private_pages=1000)
        self.fake.add(101, "chromium", 100, private_pages=500)
        self.fake.add(102, "node", 100, private_pages=10)  # a node under the browser
        self.fake.add(200, "claude", 1, private_pages=300)
        self.fake.add(201, "node", 200, private_pages=50)  # MCP server under the agent
        self.fake.add(300, "node", 1, private_pages=70)  # plain dev runtime
        self.fake.add(301, "esbuild", 300, private_pages=5)  # inherits dev
        self.fake.add(400, "Hyprland", 1, private_pages=40)
        self.fake.add(401, "alacritty", 400, private_pages=20)  # desktop does not pass down
        out = self.stats()
        cats = {c["key"]: c for c in out["categories"]}
        self.assertEqual(cats["browsers"]["procs"], 3)
        self.assertEqual(cats["browsers"]["private_kb"], 1510 * PAGE_KB)
        self.assertEqual(cats["agents"]["procs"], 2)
        self.assertEqual(cats["dev"]["procs"], 2)
        self.assertEqual(cats["desktop"]["procs"], 1)
        self.assertEqual(cats["other"]["procs"], 1)
        # Sorted by memory, largest first.
        self.assertEqual(out["categories"][0]["key"], "browsers")

    def test_first_scan_has_no_cpu_figures(self):
        self.fake.add(10, "yes", 1, ticks=100)
        out = self.stats()
        self.assertFalse(out["cpuReady"])
        self.assertEqual(out["topProcs"][0]["cpu"], -1)

    def test_cpu_is_a_delta_between_scans(self):
        self.fake.add(10, "yes", 1, ticks=100, start=5)
        self.stats()
        self.now += 10
        self.fake.add(10, "yes", 1, ticks=100 + 5 * CLK, start=5)  # 5 s of CPU in 10 s
        out = self.stats()
        self.assertTrue(out["cpuReady"])
        self.assertAlmostEqual(out["topProcs"][0]["cpu"], 50.0, places=1)

    def test_reused_pid_gets_no_history(self):
        self.fake.add(10, "old", 1, ticks=100, start=5)
        self.stats()
        self.now += 10
        self.fake.add(10, "new", 1, ticks=10_000, start=77)
        out = self.stats()
        self.assertEqual(out["topProcs"][0]["cpu"], -1)
        self.assertEqual(out["alerts"], [])

    def test_cpu_alert_needs_sustained_load(self):
        ticks = 0
        self.fake.add(10, "spin", 1, ticks=ticks, start=5)
        self.stats()
        alerts_seen = []
        # Panel-open cadence: a scan every 3 s at 100% of a core.
        for _ in range(6):
            self.now += 3
            ticks += 3 * CLK
            self.fake.add(10, "spin", 1, ticks=ticks, start=5)
            alerts_seen.append(len(self.stats()["alerts"]))
        # Not on the first hot sample; only once 15 s of load has built up.
        self.assertEqual(alerts_seen[0], 0)
        self.assertEqual(alerts_seen[3], 0)
        self.assertEqual(alerts_seen[4], 1)

    def test_cpu_alert_resets_when_load_drops(self):
        ticks = 0
        self.fake.add(10, "spin", 1, ticks=ticks, start=5)
        self.stats()
        for _ in range(6):
            self.now += 3
            ticks += 3 * CLK
            self.fake.add(10, "spin", 1, ticks=ticks, start=5)
            self.stats()
        self.now += 3  # idle for one scan
        self.fake.add(10, "spin", 1, ticks=ticks, start=5)
        self.assertEqual(self.stats()["alerts"], [])
        self.now += 3
        ticks += 3 * CLK
        self.fake.add(10, "spin", 1, ticks=ticks, start=5)
        self.assertEqual(self.stats()["alerts"], [])

    def test_slow_cadence_needs_two_hot_windows(self):
        self.fake.add(10, "spin", 1, ticks=0, start=5)
        self.stats()
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=30 * CLK, start=5)
        self.assertEqual(self.stats()["alerts"], [])
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=60 * CLK, start=5)
        alerts = self.stats()["alerts"]
        self.assertEqual(len(alerts), 1)
        self.assertEqual(alerts[0]["type"], "high-cpu")

    def test_cpu_threshold_is_configurable(self):
        self.fake.add(10, "spin", 1, ticks=0, start=5)
        self.stats()
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=15 * CLK, start=5)  # 50%
        self.stats("--cpu-alert", "80")
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=30 * CLK, start=5)
        self.assertEqual(self.stats("--cpu-alert", "80")["alerts"], [])
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=45 * CLK, start=5)
        self.stats("--cpu-alert", "40")
        self.now += 30
        self.fake.add(10, "spin", 1, ticks=60 * CLK, start=5)
        self.assertEqual(len(self.stats("--cpu-alert", "40")["alerts"]), 1)

    def test_ram_alert(self):
        mb = 1024 // PAGE_KB
        self.fake.add(10, "hog", 1, private_pages=3000 * mb)
        self.fake.add(11, "small", 1, private_pages=10 * mb)
        out = self.stats("--ram-alert-mb", "2048")
        self.assertEqual([a["pid"] for a in out["alerts"]], [10])
        self.assertEqual(out["alerts"][0]["type"], "high-ram")

    def test_output_is_bounded_and_sanitized(self):
        for pid in range(10, 40):
            self.fake.add(pid, "<b>x</b>", 1, private_pages=1000 + pid,
                          cmdline="evil " + "A" * 500 + " \x1b[2J")
        out = self.stats("--ram-alert-mb", "64")
        self.assertEqual(len(out["topProcs"]), self.ctl.TOP_LIMIT)
        self.assertLessEqual(len(out["alerts"]), self.ctl.ALERT_LIMIT)
        for p in out["topProcs"]:
            self.assertLessEqual(len(p["cmd"]), self.ctl.CMD_LIMIT)
            self.assertNotIn("\x1b", p["cmd"])

    def test_desktop_session_is_not_killable(self):
        self.fake.add(50, "Hyprland", 1, private_pages=5000)
        self.fake.add(60, "pipewire", 1, private_pages=4000)
        self.fake.add(70, "firefox", 1, private_pages=3000)
        out = self.stats()
        killable = {p["comm"]: p["killable"] for p in out["topProcs"]}
        self.assertFalse(killable["Hyprland"])
        self.assertFalse(killable["pipewire"])
        self.assertTrue(killable["firefox"])

    def test_helper_ancestors_are_not_killable(self):
        # quickshell (the shell running the helper) under the session.
        self.fake.add(500, "launcher", 1, private_pages=4000)
        self.fake.add(501, "shellhost", 500, private_pages=3000)
        with mock.patch.object(self.ctl.os, "getppid", lambda: 501):
            out = self.stats()
        killable = {p["pid"]: p["killable"] for p in out["topProcs"]}
        self.assertFalse(killable[500])
        self.assertFalse(killable[501])

    def test_vanished_process_mid_scan_is_skipped(self):
        self.fake.add(10, "a", 1)
        os.makedirs(os.path.join(self.proc_root, "11"))  # no stat file
        self.assertEqual(self.stats()["processCount"], 1)

    def test_corrupt_state_is_ignored(self):
        os.makedirs(self.state)
        with open(os.path.join(self.state, "prev"), "w") as f:
            f.write("not a number\n1 2 3 4 5\n")
        self.fake.add(10, "a", 1)
        self.assertFalse(self.stats()["cpuReady"])


class TestAlertOrder(CtlTestCase):
    def test_alert_order_is_stable_when_cpu_fluctuates(self):
        # Two equally hot processes: their order must not flip with noise.
        self.fake.add(10, "older", 1, ticks=0, start=5)
        self.fake.add(20, "newer", 1, ticks=0, start=50)
        self.stats()
        orders = []
        t10 = t20 = 0
        for i in range(6):
            self.now += 10
            t10 += int((9.9 if i % 2 else 10) * CLK)
            t20 += int((10 if i % 2 else 9.9) * CLK)
            self.fake.add(10, "older", 1, ticks=t10, start=5)
            self.fake.add(20, "newer", 1, ticks=t20, start=50)
            alerts = self.stats()["alerts"]
            if len(alerts) == 2:
                orders.append([a["pid"] for a in alerts])
        self.assertTrue(orders)
        self.assertTrue(all(o == [10, 20] for o in orders), orders)


class TestKill(CtlTestCase):
    FAKE_PIDFD = 777

    def setUp(self):
        super().setUp()
        # A fake /proc has no real processes to pin: hand out a marker fd and
        # record what is opened and signalled, and in what order.
        self.events = []

        def open_pidfd(pid):
            if not os.path.isdir(os.path.join(self.proc_root, str(pid))):
                raise ProcessLookupError(pid)
            self.events.append(("open", pid))
            return self.FAKE_PIDFD

        real_read = self.ctl.read_text

        def read_text(path, limit):
            self.events.append(("read", path))
            return real_read(path, limit)

        for name, fn in (("open_pidfd", open_pidfd), ("read_text", read_text)):
            patcher = mock.patch.object(self.ctl, name, fn)
            patcher.start()
            self.addCleanup(patcher.stop)
        # Record closing the marker fd; any other fd is closed for real.
        self.closed = []
        real_close = os.close

        def close(fd):
            if fd == self.FAKE_PIDFD:
                self.closed.append(fd)
            else:
                real_close(fd)

        closer = mock.patch.object(self.ctl.os, "close", close)
        closer.start()
        self.addCleanup(closer.stop)

    def kill(self, pid, start):
        with mock.patch.object(self.ctl, "send_term") as k, \
                mock.patch.object(self.ctl.os, "kill") as raw_kill:
            code, out = self.run_ctl("kill", str(pid), str(start))
        raw_kill.assert_not_called()
        return code, out, k

    def test_terminates_matching_process(self):
        self.fake.add(10, "spin", 1, start=5)
        code, out, k = self.kill(10, 5)
        self.assertEqual(code, 0)
        self.assertTrue(out["ok"])
        self.assertEqual((out["code"], out["name"], out["pid"]), ("sent", "spin", 10))
        k.assert_called_once_with(self.FAKE_PIDFD)
        self.assertEqual(self.closed, [self.FAKE_PIDFD])

    def test_pins_process_before_confirming_identity(self):
        # The start time must be read after the pidfd is open, so the match
        # proves the pidfd is the confirmed process.
        self.fake.add(10, "spin", 1, start=5)
        self.kill(10, 5)
        stat = os.path.join(self.proc_root, "10", "stat")
        order = [e for e in self.events if e == ("open", 10) or e == ("read", stat)]
        self.assertEqual(order[:2], [("open", 10), ("read", stat)])

    def test_process_exiting_before_signal_sends_nothing_elsewhere(self):
        # The pinned process exits during the checks: the signal through its
        # pidfd fails, and no PID-based signal is tried instead.
        self.fake.add(10, "spin", 1, start=5)
        with mock.patch.object(self.ctl, "send_term", side_effect=ProcessLookupError), \
                mock.patch.object(self.ctl.os, "kill") as raw_kill:
            code, out = self.run_ctl("kill", "10", "5")
        self.assertEqual(code, 1)
        self.assertEqual(out["code"], "gone")
        raw_kill.assert_not_called()

    def test_refuses_reused_pid(self):
        self.fake.add(10, "spin", 1, start=6)
        code, out, k = self.kill(10, 5)
        self.assertEqual(code, 1)
        self.assertFalse(out["ok"])
        self.assertEqual(out["code"], "reused")
        k.assert_not_called()

    def test_refuses_protected_comm(self):
        self.fake.add(10, "Hyprland", 1, start=5)
        code, out, k = self.kill(10, 5)
        self.assertEqual(code, 1)
        self.assertEqual((out["code"], out["name"]), ("session", "Hyprland"))
        k.assert_not_called()

    def test_refuses_own_ancestors(self):
        self.fake.add(500, "launcher", 1, start=5)
        self.fake.add(501, "shellhost", 500, start=6)
        with mock.patch.object(self.ctl.os, "getppid", lambda: 501):
            code, _, k = self.kill(500, 5)
        self.assertEqual(code, 1)
        k.assert_not_called()

    def test_refuses_pid_one_and_garbage(self):
        for args in (("1", "1"), ("abc", "1"), ("10",)):
            with mock.patch.object(self.ctl, "send_term") as k:
                code, out = self.run_ctl("kill", *args)
            self.assertEqual(code, 1)
            k.assert_not_called()

    def test_refuses_other_users(self):
        self.fake.add(10, "spin", 1, start=5)
        with mock.patch.object(self.ctl, "owner_uid", lambda pid: os.getuid() + 1):
            code, out, k = self.kill(10, 5)
        self.assertEqual(code, 1)
        self.assertEqual(out["code"], "other-user")
        k.assert_not_called()

    def test_missing_process(self):
        code, out, k = self.kill(4242, 5)
        self.assertEqual(code, 1)
        self.assertEqual(out["code"], "gone")
        k.assert_not_called()


class TestRealProc(unittest.TestCase):
    """Runs the helper as a subprocess against this machine's /proc."""

    def test_runs_and_prints_valid_json(self):
        import subprocess
        with tempfile.TemporaryDirectory() as state:
            env = dict(os.environ, MEMORY_WATCH_STATE_DIR=state)
            env.pop("PROC_ROOT", None)
            out = subprocess.run([CTL, "stats"], capture_output=True, env=env, timeout=30, check=True)
        data = json.loads(out.stdout)
        self.assertGreater(data["processCount"], 0)
        self.assertEqual(len(data["categories"]), 5)

    def test_terminates_a_real_process_through_its_pidfd(self):
        import subprocess
        child = subprocess.Popen(["sleep", "60"])
        try:
            with open(f"/proc/{child.pid}/stat") as f:
                start = f.read().rsplit(")", 1)[1].split()[19]
            env = dict(os.environ)
            env.pop("PROC_ROOT", None)
            out = subprocess.run([CTL, "kill", str(child.pid), start],
                                 capture_output=True, env=env, timeout=30)
            data = json.loads(out.stdout)
            self.assertEqual(data["code"], "sent", data)
            self.assertEqual(child.wait(timeout=10), -15)
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()

    def test_wrong_start_time_leaves_a_real_process_alone(self):
        import subprocess
        child = subprocess.Popen(["sleep", "60"])
        try:
            env = dict(os.environ)
            env.pop("PROC_ROOT", None)
            out = subprocess.run([CTL, "kill", str(child.pid), "1"],
                                 capture_output=True, env=env, timeout=30)
            self.assertEqual(json.loads(out.stdout)["code"], "reused")
            self.assertIsNone(child.poll())
        finally:
            child.kill()
            child.wait()


if __name__ == "__main__":
    unittest.main()
