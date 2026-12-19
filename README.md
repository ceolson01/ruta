# Ruta

*Ruta* is Swedish for a square or a pane; a windowpane is a *fönsterruta*.

A small macOS menu bar app that arranges windows:

- **Snapping**: halves, quarters, thirds, maximize, center, and moving windows
  between displays, all from the keyboard (Ctrl+⌥ + a key).
- **A smart grid** that tiles many windows at once. Six windows become 2×3, never 1×6. It can tile
  the frontmost app's windows, every visible window, a saved group of apps, apps you pick on
  the fly, or windows you've marked.

## Building

Requirements: macOS 26+, Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```sh
cp Config/Signing.xcconfig.example Config/Signing.xcconfig   # then add your team ID
make test      # unit tests
make run       # build and launch "Ruta Dev"
make install   # build Release and install /Applications/Ruta.app
```

Ruta needs Accessibility permission to move other apps' windows. It asks on first launch.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how it's put together.

## License

MIT. See [LICENSE](LICENSE).
