# Mooring design

Approved 2026-12-29. Started as "Portly"; renamed because other macOS port tools already use that name.

A small macOS menu bar app that shows which project is listening on which port.

- Swift + AppKit, native `NSMenu`, no WebView, no dependencies. Memory target: under 30 MB. macOS 13+.
- Row: port, project name, process name, ✕. Clicking a row opens `http://localhost:<port>`.
- ✕ sends SIGTERM. If the process is still alive after 3 seconds, "Force Quit" appears (SIGKILL).
- Project name: the git root of the process's working directory, or that directory's own name outside git.
- Everything without a project (system services, Homebrew services, installed apps) is dimmed at the bottom and has no ✕.
- Ports are scanned when the menu opens, and the count beside the icon is updated then. No background polling.
- "Open at Login" toggle and Quit. English UI, MIT license, GitHub Releases.

Not in the first version: CPU/RAM graphs, history, remote servers.

Known limit: without root, macOS only reveals the current user's processes.

## Added after the first build (approved 2026-12-29)

What sets it apart: find the dev servers you forgot to stop.

- Each project row shows how long the process has been running: `5m`, `2h`, `51d`.
- Project servers running for more than 3 days move to a "Forgotten" section with one "Stop All" button. It sends SIGTERM only; a stubborn process gets its own "Force Quit". Claude Code sessions (`claude`) are never listed as forgotten.
- Ports published by OrbStack or Docker Desktop show the container: `project · service` from the Compose labels, otherwise the container name. Read from the Docker socket, only when such a port is listed, giving up after 0.3 seconds. Containers have no ✕.

## CPU and memory (requested 2026-12-29)

- Project rows show CPU (percent of one core) and memory (physical footprint, as in Activity Monitor), summed over the server and its descendants. A descendant that has its own row counts there instead.
- Measured every second while the menu is open, never while it is closed. CPU appears after the first second, because it needs two measurements.
- Services and containers do not show it: one process often stands behind many of those rows.

## Only what you can act on (requested 2026-12-29)

- Dimmed rows without a ✕ looked like closed ports. Services and installed apps moved to an "Other Ports" submenu; containers stay in the menu in the normal color.
- While the menu is open, ports are scanned again every second, so a port that closes leaves the list.
