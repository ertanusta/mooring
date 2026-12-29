<p align="center"><img src="assets/icon.png" width="128" alt="Mooring icon"></p>

<h1 align="center">Mooring</h1>

<p align="center">Find the dev servers you forgot to stop, from the macOS menu bar.</p>

- **Projects first.** Each row shows the port, the project folder, the program and how long it has been running.
- **Forgotten servers.** Anything running for more than 3 days gets its own section, and one click stops them all. Claude Code sessions are left out.
- **Container names.** Ports from OrbStack or Docker Desktop show the container behind them, such as `shop · postgres`.
- **Click a row** to open it in your browser.
- **Click ✕** to stop the server. If it is still running after 3 seconds, you can force it to quit.
- **System services and installed apps** are listed below the projects, without a ✕.
- **Light.** Native Swift and AppKit, no dependencies, about 15 MB of memory. It looks at ports when you open the menu, not in the background, so the number beside the icon is from the last time you opened it.

It lists TCP ports of your own user's processes. macOS hides other users' processes, such as those run by root.

## Build

Needs macOS 13 or later and the Xcode Command Line Tools.

```sh
scripts/test.sh    # run the tests
scripts/build.sh   # build dist/Mooring.app
swift scripts/icon.swift   # redraw the icon
```

`Mooring.app/Contents/MacOS/Mooring --list` prints the same list in the terminal.

## License

[MIT](LICENSE)
