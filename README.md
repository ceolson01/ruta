<img src="App/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="96" alt="">

# Ruta

A small window tiler for Mac. Snap windows with a shortcut, or tile many of them into a tidy grid.

[Website](https://ceolson01.github.io/ruta/)

## Install

Paste this into Terminal.

```sh
curl -fsSL https://ceolson01.github.io/ruta/install.sh | bash
```

Or [download Ruta](https://github.com/ceolson01/ruta/releases/latest/download/Ruta.zip) and drag it
to Applications. It isn't notarized, so macOS blocks it the first time you open it. Allow it in
System Settings ▸ Privacy & Security with **Open Anyway**.

Ruta needs macOS 26 or later. To update it, choose **Check for Updates…** from its menu. To remove
it, quit it and drag it to the Trash.

## Permission

Ruta moves other apps' windows, so macOS asks you to allow it under Accessibility. The welcome
window shows you what to click. If it doesn't work, see [Allowing Accessibility](docs/PERMISSION.md).

Ruta reads the position, size, title and state of your windows, not what's in them. While Snap
Areas is on, it watches the left mouse button to see a window being dragged. It doesn't see your
typing, and it only goes online when you check for updates.

## Shortcuts

| | |
|---|---|
| Tile all visible windows | ⌃⌥ W |
| Tile the front app | ⌃⌥ A |
| Halves | ⌃⌥ ← → ↑ ↓ |
| Quarters | ⌃⌥ U I J K |
| Thirds | ⌃⌥ D F G |
| Maximize | ⌃⌥ Return |
| Undo | ⌃⌥ Z |

Press one again for the next size or grid. You can also drag a window to a screen edge or corner.
The rest is in the menu and in [Using Ruta](docs/USING.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). Ruta includes [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)
by Sindre Sorhus, also [MIT](App/Resources/Licenses/KeyboardShortcuts-LICENSE.txt).
