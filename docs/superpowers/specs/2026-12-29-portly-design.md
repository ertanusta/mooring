# Portly design

Approved 2026-12-29. "Portly" is a working name: other macOS port tools already use it, so pick another before publishing.

A small macOS menu bar app that shows which project is listening on which port.

- Swift + AppKit, native `NSMenu`, no WebView, no dependencies. Memory target: under 30 MB. macOS 13+.
- Row: port, project name, process name, ✕. Clicking a row opens `http://localhost:<port>`.
- ✕ sends SIGTERM. If the process is still alive after 3 seconds, "Force Quit" appears (SIGKILL).
- Project name: the git root of the process's working directory, or that directory's own name outside git.
- Everything without a project (system services, Homebrew services, installed apps) is dimmed at the bottom and has no ✕.
- Ports are scanned when the menu opens, and the count beside the icon is updated then. No background polling.
- "Open at Login" toggle and Quit. English UI, MIT license, GitHub Releases.

Not in the first version: CPU/RAM graphs, history, remote servers, Docker container names.

Known limit: without root, macOS only reveals the current user's processes.
