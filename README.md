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

## Allowing Accessibility

macOS lets an app move other apps' windows only after you allow it under Accessibility. You do
this once per build: the installed Ruta and the development build Ruta Dev are separate entries.
Both builds are signed with your team, so the permission survives rebuilds.

<img src="docs/images/onboarding.png" width="640" alt="Ruta's welcome window: Let Ruta arrange your windows, with three illustrated steps and a heads-up about macOS's warnings">

The welcome window shows each step and warns, before you start, that macOS will show red
warnings about your data. It shows them for every app that arranges windows, because it has no
narrower permission to give.

**macOS 27.3 and later**

1. Open Ruta. Its welcome window shows the two steps below. If you closed it, choose **Allow
   Accessibility Access…** from the menu bar icon. Click **Open System Settings**. This opens
   Privacy & Security ▸ Accessibility, which macOS 27.3 titles **System & App Protection
   Override**. Ruta's window stays on top and moves beside System Settings, so the steps stay in
   view.
2. Click **+** under the list and choose **Ruta** in Applications. Ruta Dev isn't in
   Applications: click **Copy Path** in its welcome window, press ⇧⌘G in the file chooser, and
   paste.
3. macOS asks you to **Choose Apps for "Ruta" to Control**. Click **Override System Protections**,
   the plain button on the left (macOS highlights **Choose Apps** instead), so Ruta can arrange
   every app's windows. A second sheet then lists everything the permission allows, and
   **Allow** stays off until you click OK on each item. It's broad because macOS can't limit
   Accessibility to window positions: the same API can read and operate any app's interface.
   Ruta uses it to read window positions, sizes and titles, and to move and resize windows,
   nothing else, and it has no networking code. **Choose Apps** also works, but then Ruta skips the windows of every app you
   didn't pick.
4. Confirm with Touch ID or your password. Ruta notices right away and comes forward with "Ruta is
   ready" and a shortcut to try. You don't need to restart it.

<img src="docs/images/onboarding-ready.png" width="420" alt="Ruta is ready: press Control-Option-W to arrange every window">

Why the **+**: on 27.3 macOS shows its own permission prompt only to apps with Apple's
assistive-technology entitlement. Ruta doesn't have it, so it can't add itself to the list, and
you add it by hand.

**Before macOS 27.3**, clicking **Open System Settings** also adds Ruta to the Accessibility list,
and the welcome window shows one step: turn on the switch next to Ruta.

**If it doesn't work**, follow what macOS decided:

```sh
log show --last 10m --info --predicate 'process == "universalAccessAuthWarn" AND eventMessage CONTAINS "event="'
log stream --predicate 'subsystem BEGINSWITH "com.curtisolson.Ruta"'   # Ruta logs "Accessibility access is now …"
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how it's put together.

## License

MIT. See [LICENSE](LICENSE).
