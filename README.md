# Memory Watch

**A health monitor that doesn't make the machine sick.** RAM and memory
pressure in the bar, memory grouped by what is actually using it, and an
alert when a process runs hot or grows huge, all for a fraction of a percent
of one CPU core.

An [Omarchy](https://omarchy.org/) bar plugin. Plenty of system monitors show
you a CPU graph. This one answers the question you have when the fans spin
up or the desktop starts to stutter: *what is eating this machine, and is it
actually in trouble?*

![The Memory Watch popup, with memory by category and top processes](preview.png)

## What it gives you

- **RAM in the bar, read straight from `/proc`.** The bar figure and memory
  pressure come from `/proc/meminfo` and `/proc/pressure/memory`, read in
  place. No process is started to update the bar.
- **Memory pressure, not just memory used.** "85% used" can be perfectly
  healthy; Linux uses spare RAM as cache. The kernel's own stall figure
  (PSI) says whether tasks are actually *waiting* for memory, and the icon
  turns to a warning when they are.
- **Memory by what owns it.** Browsers, AI agents (Claude Code, Codex,
  opencode, Gemini, aider…), dev tools and services, the desktop session,
  and everything else. Apps own the processes they start: the dozens of
  Chromium renderers count as the browser, and the node MCP servers under
  Claude count as the agent.
- **Private memory, so nothing is counted twice.** Adding up RSS counts
  every shared library once per process and makes a browser look several
  times its real size. Memory Watch counts each process's private
  (anonymous) memory.
- **Alerts that mean something.** CPU is measured between two scans, not as
  `ps`'s lifetime average. A process is flagged only after staying above the
  threshold for at least 15 seconds, so a compile or a page load does not
  set it off. A single process holding more than the memory threshold is
  flagged too.
- **Terminate safely.** Every terminate asks first, with the dialog on
  *Cancel*. The helper pins the process with a pidfd, confirms through its
  start time that it is the one you confirmed, and sends `SIGTERM` (not
  `SIGKILL`) through that pidfd, so a reused PID is never signalled. It
  refuses your desktop session outright: Hyprland, the shell, PipeWire,
  systemd, D-Bus and so on have no terminate button at all. Other users'
  processes are left alone too.

## Install

```bash
omarchy plugin add https://github.com/leandrooricchio/omarchy-memory-watch.git --enable
```

Click the memory icon in the bar to open the popup; right-click it to refresh.
In the popup, `r` refreshes and `Esc` closes.

### Removing it

```bash
omarchy plugin remove io.github.leandrooricchio.memory-watch
```

The only file it ever writes is the small `$XDG_RUNTIME_DIR/memory-watch/prev`
(a RAM-backed tmpfs that is cleared at logout), so there is nothing else to
clean up.

## Resource budget

The point of a health monitor is to stay out of the way, especially when the
machine is struggling. How it does that:

| What | When | Cost |
| --- | --- | --- |
| Bar RAM and pressure | every 5 s (configurable) | two `/proc` reads, no process started |
| Process scan (alerts) | every 30 s with the popup closed (configurable, or off) | one short-lived helper, about 40 ms of CPU on a desktop with ~700 processes |
| Process scan (popup) | every 3 s, only while the popup is open | same |

At the defaults, the scan works out to about **0.1% of one core** at rest.
More details:

- **One scanner, however many monitors.** The bar exists once per monitor;
  only the first instance reads and scans, and hands the results to the
  others.
- **No `ps`.** The helper reads `/proc/<pid>/stat` and `/proc/<pid>/statm`
  only. It does not read every process's command line, which can block
  under memory pressure; it reads that only for the few processes it shows.
- **First to go under pressure.** The helper lowers its own priority
  (`nice 10`) and raises its own OOM score, so if memory runs out the kernel
  kills the monitor, not your work.
- **Cannot wedge the widget.** A scan that has not finished after 10 seconds
  is abandoned, so the next one still runs.
- **The popup is built the first time you open it**, not at shell startup.

## Settings

Open the bar settings for the widget (or edit its entry in
`~/.config/omarchy/shell.json`):

| Key | Default | Meaning |
| --- | --- | --- |
| `refreshSec` | `5` | Bar RAM and pressure refresh, in seconds (2–60). |
| `scanIntervalSec` | `30` | Background alert scan while the popup is closed, in seconds (10–600). `0` scans only while the popup is open. |
| `cpuAlertPct` | `80` | CPU alert threshold, as % of one core (100 = one full core). |
| `ramAlertMb` | `2048` | Memory alert threshold for a single process, in MB of private memory. |

## Translations

English and Brazilian Portuguese, following Setup > Language without a
restart. Strings live in `i18n/<language>.json`, one flat catalog per
Omarchy language code; a missing string falls back to English. To add a
language, copy `en.json` to the new code and translate the values, keeping
every `%1` placeholder. `node tests/model.test.js` checks that each catalog
has every key with the same placeholders.

## Privacy

Everything stays on your machine. Memory Watch reads `/proc` and nothing
else: no network access and no privileges. Process names and command lines
are shown as plain text, never rendered as markup.

## Requirements

Omarchy (its shell, Quickshell, ships the UI) and `python3`, which Omarchy
already depends on. Memory pressure needs a kernel with PSI enabled, as
Arch's is; without it the line is simply hidden.

## Development

```bash
node tests/model.test.js
python3 -m unittest discover -s tests
omarchy plugin validate .
```

`bin/memory-watch-ctl stats` prints the scan as JSON, and
`PROC_ROOT=/some/fake/proc` points it at a fake `/proc`, which is what the
tests do.

## Contributing

Found a bug or have an idea? [Open an issue](https://github.com/leandrooricchio/omarchy-memory-watch/issues/new/choose). To
send a change, read [CONTRIBUTING.md](CONTRIBUTING.md) first: every change
goes through a pull request. Report security problems
[privately](https://github.com/leandrooricchio/omarchy-memory-watch/security/advisories/new).

## License

MIT
