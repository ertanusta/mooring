# Portly

See which project is using which port, from the macOS menu bar.

> Portly is a working name and will change before the first release.

- **Projects first.** Each row shows the port, the project folder and the program.
- **Click a row** to open it in your browser.
- **Click ✕** to stop the server. If it is still running after 3 seconds, you can force it to quit.
- **System services and installed apps** are listed below the projects, without a ✕.
- **Light.** Native Swift and AppKit, no dependencies, about 15 MB of memory. It looks at ports when you open the menu, not in the background, so the number beside the icon is from the last time you opened it.

It lists TCP ports of your own user's processes. macOS hides other users' processes, such as those run by root. Ports of Docker containers appear under the app that runs them, such as OrbStack.

## Build

Needs macOS 13 or later and the Xcode Command Line Tools.

```sh
scripts/test.sh    # run the tests
scripts/build.sh   # build dist/Portly.app
```

`Portly.app/Contents/MacOS/Portly --list` prints the same list in the terminal.

## License

[MIT](LICENSE)
