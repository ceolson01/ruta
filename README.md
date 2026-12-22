<img src="App/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="96" alt="">

# Ruta

A small, free macOS menu bar app that arranges windows. See it in action at
**[ceolson01.github.io/ruta](https://ceolson01.github.io/ruta/)**.

- **Snapping**: halves, quarters, thirds, maximize, center, and moving windows
  between displays, all from the keyboard (Ctrl+⌥ + a key).
- **A smart grid** that tiles many windows at once. Six windows become 2×3, never 1×6. It can tile
  the frontmost app's windows, every visible window, a saved group of apps, apps you pick on
  the fly, or windows you've marked.
- **Drag-to-snap**: drag a window to a screen edge or corner, see where it will go, and let go.
  Drag it away again and it gets its own size back.

## Install

Open Terminal (press ⌘Space, type **Terminal**, press Return), paste this, and press Return:

```sh
curl -fsSL https://ceolson01.github.io/ruta/install.sh | bash
```

That's it. Ruta is now in Applications, and its welcome window shows you how to
[let it move windows](#allowing-accessibility). You need macOS 26 or later.

The [script](site/install.sh) downloads the latest release, checks that it's signed with Ruta's
certificate, copies it to Applications and opens it. It doesn't ask for your password.

**Update:** run the same command again. Your settings and permission are kept.

**Uninstall:** quit Ruta from its menu and drag it from Applications to the Trash. Its settings are
in `~/Library/Application Support/Ruta`, if you want those gone too.

<details>
<summary><b>Install without Terminal</b></summary>

Ruta isn't notarized by Apple, so macOS blocks a copy downloaded in a browser until you allow it
once:

1. [Download Ruta.zip](https://github.com/ceolson01/ruta/releases/latest/download/Ruta.zip), open
   it, and drag **Ruta** to Applications.
2. Open Ruta. When macOS says it can't check the app, click **Done**.
3. Open System Settings ▸ Privacy & Security, scroll down to Security, and click **Open Anyway**.
   The button is there for about an hour after you try to open Ruta.

</details>

## Allowing Accessibility

macOS lets an app move other apps' windows only after you allow it under Accessibility.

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
2. Click **+** under the list and choose **Ruta** in Applications. (A copy outside Applications
   isn't listed: its welcome window then offers **Copy Path**, for pasting into the file chooser's
   Go to Folder, ⇧⌘G.)
3. macOS asks you to **Choose Apps for "Ruta" to Control**. Click **Override System Protections**,
   the plain button on the left (macOS highlights **Choose Apps** instead), so Ruta can arrange
   every app's windows. A second sheet then lists everything the permission allows, and
   **Allow** stays off until you click OK on each item. It's broad because macOS can't limit
   Accessibility to window positions: the same API can read and operate any app's interface.
   Ruta uses it to read window positions, sizes and titles, and to move and resize windows,
   nothing else. It watches the left mouse button while Snap Areas is on, to see a window
   dragged to an edge, and never the keyboard. It has no networking code. **Choose Apps** also
   works, but then Ruta skips the windows of every app you didn't pick.
4. Confirm with Touch ID or your password. Ruta notices right away and comes forward with "Ruta is
   ready" and a shortcut to try. You don't need to restart it. **Open System Settings** stays in
   that window, for when you want to change the permission later.
   **Open at login** is there too, and in Settings ▸ General.

<img src="docs/images/onboarding-ready.png" width="420" alt="Ruta is ready: press Control-Option-W to arrange every window, an Open at login checkbox, and Open System Settings and Done buttons">

If your change in System Settings doesn't reach Ruta, the welcome window says so straight away,
instead of showing the same steps. That happens when you allow a different app, such as Ruta
when you're running Ruta Dev, or when an entry is left from a copy signed differently. It names
the app to look for, and suggests removing an existing entry with **−** before adding it again.

<img src="docs/images/onboarding-missed.png" width="640" alt="Ruta Dev still isn't allowed: System Settings changed, but not for Ruta Dev. Check the name, then try again.">

Why the **+**: on 27.3 macOS shows its own permission prompt only to apps with Apple's
assistive-technology entitlement. Ruta doesn't have it, so it can't add itself to the list, and
you add it by hand.

**Before macOS 27.3**, clicking **Open System Settings** also adds Ruta to the Accessibility list,
and the welcome window shows one step: turn on the switch next to Ruta.

**If it doesn't work**, follow what macOS decided:

```sh
/usr/bin/log show --last 10m --info --predicate 'process == "universalAccessAuthWarn" AND eventMessage CONTAINS "event="'
/usr/bin/log stream --level info --predicate 'subsystem BEGINSWITH "com.curtisolson.Ruta"'
# Ruta logs "Accessibility access is now …", or "… settings changed, but Ruta's access is still …"
```

Ruta logs what happened (command outcomes, drag-to-snap drops, monitors starting) at info, and
why a window was skipped at debug. Add `--level debug` to the stream for those, or `--info
--debug` to `log show`.

## Using it

**The menu** lists every action in sections: halves, quarters, thirds, size and position,
displays, tiling, marked windows, and undo. Each item has a small diagram of where the window goes,
and its shortcut. Saved groups are in a Groups submenu under tiling. The Shortcuts tab in
Settings lists the same sections, and is where you change a shortcut.

**Repeat-press cycling.** Press a snap shortcut again and the window cycles through sizes
(½, ⅔, ⅓). Press a tile shortcut again and it tries the next grid shape. Both only work while
the windows are still where Ruta put them.

**Groups.** Settings ▸ Groups saves a set of apps. Each group gets a shortcut, which you can
change in Shortcuts, and is in the menu's Groups submenu.

**The picker** (Ctrl+⌥+P) lists apps with windows. Check the ones to tile and press Return.

**Marking.** Ctrl+⌥+M marks or unmarks the focused window. Ctrl+⌥+⇧+M tiles the marked ones.

**Tiling** (Settings ▸ Tiling) sets leftover cells, window order, grid size and whether a repeat
press cycles. On a portrait display the column and row limits swap, so the grid stacks windows
down the long side. **General** sets the gaps (none by default, so windows sit flush), the menu bar
icon, ignored apps and Open at login.

**Snap Areas** (Settings ▸ Snap Areas) is on by default: drag a window to the left or right
edge for a half, the top edge to maximize, or a corner for a quarter. A preview shows where the
window will land, and releasing snaps it. Drag a snapped or tiled window away and it gets its
own size back once the pointer is a few points from where you grabbed it, with that spot still
under the pointer, so a click on its title bar leaves it be (also on by default: **Restore size
when dragged away**). A window you've made larger or smaller since keeps that size, and so does
one Undo just put back, since Undo can't tell whose size that was. The tab turns these off or
switches individual zones. macOS has its own drag-to-tile, which acts on the same drags, so turn
off its tiling switches; the tab says which. Drag-to-snap watches the left mouse button, and
never the keyboard.

**Restore and Undo.** Restore (Ctrl+⌥+⌫) puts a window Ruta moved back where you had it, and
Undo (Ctrl+⌥+Z) puts back the last layout. Getting its size back as you drag a window away
isn't a layout, so Undo skips it. Drop the window on a zone and Restore still knows where you
had it before.

**Open at login** is in Settings ▸ General. If macOS wants your approval, the setting says so
and has a button to open Login Items & Extensions in System Settings.

**Config.** Settings are saved in `~/Library/Application Support/Ruta/config.json`
(`Ruta Dev` for the development build). Edit it by hand and Ruta reloads it live.

**URLs.** `ruta://run?command=snap-left-half` runs a command. The identifiers are listed in
[RutaCommand+Identifier.swift](Packages/RutaKit/Sources/RutaCore/Commands/RutaCommand+Identifier.swift).

## Building

You only need this to work on Ruta itself. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) shows how
it's put together, and [docs/RELEASING.md](docs/RELEASING.md) how a release is made.

Requirements: macOS 26+, Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```sh
cp Config/Signing.xcconfig.example Config/Signing.xcconfig   # then add your team ID
make test      # unit tests
make run       # build Debug, install it as /Applications/Ruta Dev.app, and launch it
make install   # build Release and install /Applications/Ruta.app
make release   # build the Ruta.zip people download
make site      # put the website together in .build/site
make e2e       # tile a real desktop with Ruta Dev and check the result
make e2e-test  # unit-test the e2e checks on sample dumps (no desktop)
make profile   # record Ruta Dev in Instruments while you use it (see Performance)
make lint      # check formatting and style
make format    # format the Swift files in place
```

`make e2e` briefly takes focus and moves six windows of its own, never yours. It needs Ruta Dev
running (`make run`) and allowed under Accessibility. See [Scripts/e2e](Scripts/e2e/README.md).

Ruta and the development build, Ruta Dev, are separate apps to macOS, so allow each one under
Accessibility: allowing Ruta doesn't allow Ruta Dev. Both live in Applications, so System Settings'
file chooser lists them, and both are signed with your team, so the permission survives rebuilds.

New to Swift? [docs/LEARNING.md](docs/LEARNING.md) is a tour of the ideas used here and where
to read them.

## Performance

Ruta does nothing until you use it: no timers, no polling, so it uses no CPU at rest. A command
takes a few milliseconds of Ruta's own time, plus however long the apps involved take to
answer.

To see where the time goes, record Ruta Dev while you use it:

```sh
make profile                   # 30 seconds
make profile PROFILE_TIME=2m   # longer
```

Press hotkeys, tile, and drag windows while it records. The recording then opens in
Instruments, and stays in `.build/profiles/`.

| Track | What it shows |
|---|---|
| Points of Interest | Each command, drop, size restore and drag, from the moment it's queued until it's done, and how it went |
| os_signpost | The steps inside: each app's windows read or moved, with the app and what was found (`ax`); each notification an app sent (`events`); each mouse event (`input`) |
| Time Profiler | Where Ruta's CPU time went, by function |
| Hangs | Any moment Ruta's main thread was stuck for 250 ms or more |

A slow command is almost always one slow app: look for the long `Read windows` or
`Move windows` interval inside it. If Ruta is ever busy while you're not using it,
`AX notification` shows which app keeps waking it.

Without Instruments, Activity Monitor shows Ruta's CPU and memory, and Console ▸ Crash Reports
has a report if it ever crashes or hangs.

The marks are signposts (`Sources/RutaCore/Support/Signposts.swift`). They cost next to nothing
unless something is recording them, so Release builds keep them too.

## License

[MIT](LICENSE) © 2026 Curtis Olson. Ruta includes
[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus, also under
the [MIT License](App/Resources/Licenses/KeyboardShortcuts-LICENSE.txt). Both licenses are in the
app, under Settings ▸ About.
