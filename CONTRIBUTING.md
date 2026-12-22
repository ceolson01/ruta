# Contributing

Bug reports and fixes are welcome. For a new feature, open an issue before you write it: Ruta is
meant to stay small, and not every good idea will fit.

## Set up

You need macOS 26 or later, Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```sh
cp Config/Signing.xcconfig.example Config/Signing.xcconfig   # then add your team ID
make run
```

`make run` installs a separate app, Ruta Dev, next to any Ruta you already use. It needs its own
Accessibility permission. A free Apple ID is enough to sign it, and signing keeps the permission
between builds.

| | |
|---|---|
| `make test` | Unit tests |
| `make lint` | Check formatting and style |
| `make format` | Format the Swift files |
| `make build` | Build the app |
| `make e2e` | Tile real windows with Ruta Dev ([more](Scripts/e2e/README.md)) |
| `make profile` | Record Ruta Dev in Instruments ([more](docs/PERFORMANCE.md)) |
| `make site` | Build the website in `.build/site` |

## Find your way around

[ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the code is organized.
[LEARNING.md](docs/LEARNING.md) covers the Swift and macOS ideas behind it. [CLAUDE.md](CLAUDE.md)
has the full rules, for people as well as coding agents.

These matter most:

- No polling. Ruta reacts to events and does nothing in between.
- Nothing goes online except a check for updates, and nothing is read from inside a window. The app
  promises both.
- Changes to RutaCore or RutaFeatures come with tests.

## Send a pull request

Keep it to one change. Run `make test`, `make lint` and `make build` first; CI runs the same ones.
Say in the commit message why the change is needed. For anything visible, add a screenshot.

Your contribution is released under the [MIT License](LICENSE). Everyone here follows the
[code of conduct](CODE_OF_CONDUCT.md).
