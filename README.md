<p align="center"><img src="assets/icon.png" width="128" alt="Mooring icon"></p>

<h1 align="center">Mooring</h1>

<p align="center">Find the dev servers you forgot to stop, from the macOS menu bar.</p>

- **Projects first.** Each row shows the port, the project folder, the program and how long it has been running.
- **CPU and memory.** Updated every second while the menu is open, with the processes a server started counted in. 100% is one processor core.
- **Forgotten servers.** Anything running for more than 3 days gets its own section, and one click stops them all. Claude Code sessions are left out.
- **Container names.** Ports from OrbStack or Docker Desktop show the container behind them, such as `shop · postgres`.
- **Click a row** to open it in your browser.
- **Click ✕** to stop the server. If it is still running after 3 seconds, you can force it to quit.
- **System services and installed apps** are out of the way under "Other Ports", without a ✕.
- **Light.** Native Swift and AppKit, no dependencies, about 15 MB of memory. It works when you open the menu, not in the background, so the number beside the icon is from the last time you opened it.

It lists TCP ports of your own user's processes. macOS hides other users' processes, such as those run by root.

## Install

You need macOS 13 or later.

1. Download the DMG from the [latest release](https://github.com/ertanusta/mooring/releases/latest).
2. Open it and drag Mooring onto Applications.
3. Open Mooring. macOS blocks it the first time because the app is not notarized by Apple: go to **System Settings → Privacy & Security** and click **Open Anyway**.

Mooring has no Dock icon. Look for the bollard near the clock.

## Build

You need the Xcode Command Line Tools.

```sh
scripts/test.sh    # run the tests
scripts/build.sh   # build dist/Mooring.app and the DMG
swift scripts/icon.swift   # redraw the icon
```

`Mooring.app/Contents/MacOS/Mooring --list` prints the same list in the terminal.

To publish a version, raise `VERSION` in `scripts/build.sh`, commit, and run `scripts/release.sh "What changed"`. It tags the commit and uploads the DMG.

## License

[MIT](LICENSE)
