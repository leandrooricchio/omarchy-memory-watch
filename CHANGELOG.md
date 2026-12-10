# Changelog

## 2.0.2 - 2026-12-09

- Qt 6.12 (Omarchy 4.5 and later): the popup names Omarchy's colors as
  `Commons.Color`, since QtQuick now has a `Color` type of its own.
- On a bar at the left or right edge, the memory figure sits under the icon
  in a compact form (`9.4G`, `12G`) instead of running off the bar.

## 2.0.1 - 2026-12-08

- Terminate is bound to the confirmed process: the helper opens a pidfd
  first, checks the start time after that, and sends `SIGTERM` through the
  pidfd instead of the numeric PID. If the process exits and its PID is
  reused while the checks run, the new process is never signalled.

## 2.0.0 - 2026-12-01

- Renamed from Task Health to **Memory Watch**. The plugin id is now
  `io.github.leandrooricchio.memory-watch`, the repository
  `leandrooricchio/omarchy-memory-watch`, and the helper
  `bin/memory-watch-ctl`. If you installed an earlier version, remove
  `io.github.leandrooricchio.task-health` and add the plugin again; its
  settings start from the defaults.

## 1.1.0 - 2026-12-01

- Translated: English and Brazilian Portuguese, following Setup > Language
  live. Numbers use the language's decimal separator.
- Terminate results carry a code, so the confirmation line is worded in the
  user's language; the helper's English message stays for the command line.
- A process named like a placeholder (`%1`) is shown as is in the dialog.

## 1.0.1 - 2026-12-01

- The plugin id is now `io.github.leandrooricchio.task-health`, the
  reverse-DNS form the Omarchy marketplace uses. If you installed 1.0.0,
  remove `leandro.task-health` and add the plugin again.
- CI runs on the current checkout and setup-node actions with Node 24.

## 1.0.0 - 2026-12-01

First public release.

- RAM and memory pressure (PSI) in the bar, read straight from `/proc` with
  no process started.
- Memory grouped by owner (browsers, AI agents, dev tools and services,
  desktop session, everything else). Apps own the processes they start, and
  private memory is counted, so shared pages are not counted twice.
- Top processes by memory, with CPU measured between scans.
- Alerts for a process that stays above the CPU threshold for 15 seconds or
  holds more than the memory threshold. Both thresholds are configurable.
- Terminate with confirmation (starts on Cancel). PID reuse is checked by
  start time, and the desktop session and other users' processes are
  refused.
- Low overhead by design: the `/proc` helper has no `ps`, scans every 30 s
  with the popup closed (configurable, or off) and every 3 s while it is
  open, uses one scanner across all monitors, lowers its own priority,
  raises its own OOM score, and is abandoned if a scan stalls.
- Every displayed string is plain text.
