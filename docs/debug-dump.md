# Debug dump

Debug builds (Ruta Dev) write everything Ruta sees to a JSON file when they open this URL:

```sh
open -g "ruta-dev://debug/dump"
```

The file is `~/Library/Logs/Ruta/windows.json`. It's replaced atomically, so a reader never
sees half a dump. Release builds ignore the URL, because the dump contains window titles.

The menu bar menu's Debug ▸ Dump Windows writes the same dump. It asks for it directly rather
than opening the URL, because opening a URL brings the app that handles it to the front (which
`open -g` avoids), here Ruta itself, and with Ruta in front the dump would have no
`frontmostApp` or `focusedWindowID`.

The dump waits in the same queue as commands, so it describes the windows *after* every
command sent before it has finished. That makes it usable for end-to-end checks:

```sh
open -g "ruta-dev://run?command=tile-all"
open -g "ruta-dev://debug/dump"
# windows.json now shows the tiled layout
```

`open` returns before Ruta has handled the URL. A script should wait for the file to change
(compare `writtenAt`, or watch the file) rather than read it right away.

## Format

Keys are sorted and the JSON is pretty-printed. A key whose value is unknown is left out
rather than set to `null` (for example `frontmostApp` when no regular app is in front).

All rectangles use **global display coordinates**: origin at the top-left of the primary
display, y growing downward, in points.

```json
{
  "accessibility": "allApps",
  "displays": [
    {
      "frame": { "height": 1117, "width": 1728, "x": 0, "y": 0 },
      "id": 1,
      "isPrimary": true,
      "name": "Built-in Retina Display",
      "visibleFrame": { "height": 1080, "width": 1728, "x": 0, "y": 37 }
    }
  ],
  "focusedWindowID": 4211,
  "frontmostApp": { "bundleID": "com.apple.Terminal", "name": "Terminal", "pid": 812 },
  "lastCommand": {
    "command": "tile-all",
    "outcome": "applied",
    "parameters": {},
    "summary": "applied: moved 1 of 2 windows (1×2, variant 0); window#3907 appUnresponsive"
  },
  "lastLayout": {
    "command": "tile-all",
    "parameters": {},
    "placements": [
      {
        "actualFrame": { "height": 1064, "width": 852, "x": 8, "y": 45 },
        "target": { "height": 1064, "width": 852, "x": 8, "y": 45 },
        "windowID": 4211
      },
      {
        "failure": "appUnresponsive",
        "target": { "height": 1064, "width": 852, "x": 868, "y": 45 },
        "windowID": 3907
      }
    ],
    "shape": { "columns": 2, "rows": 1 },
    "variant": 0
  },
  "markedWindowIDs": [],
  "schemaVersion": 1,
  "skippedApps": [
    { "app": { "bundleID": "com.apple.Notes", "name": "Notes", "pid": 905 }, "reason": "hidden" }
  ],
  "skippedWindows": [
    {
      "app": { "bundleID": "com.apple.Terminal", "name": "Terminal", "pid": 812 },
      "id": 4388,
      "reason": "minimized",
      "title": "~/Projects — zsh"
    },
    {
      "app": { "bundleID": "com.apple.Safari", "name": "Safari", "pid": 640 },
      "id": 4102,
      "reason": "notOnScreen",
      "title": "Start Page"
    }
  ],
  "windows": [
    {
      "app": { "bundleID": "com.apple.Terminal", "name": "Terminal", "pid": 812 },
      "frame": { "height": 1064, "width": 852, "x": 8, "y": 45 },
      "id": 4211,
      "isFocused": true,
      "title": "~ — zsh"
    }
  ],
  "writtenAt": "2026-12-19T10:42:07Z"
}
```

### Top level

| Key | Type | Meaning |
|---|---|---|
| `schemaVersion` | integer | The version of this format, now `1`. It goes up when a change would break a reader. |
| `writtenAt` | string | When the dump was written, ISO 8601 in UTC. |
| `accessibility` | string | Ruta's Accessibility access: `none`, `someApps` (allowed, but some apps refuse) or `allApps`. |
| `displays` | array | Every connected display, left to right (ties top to bottom). |
| `frontmostApp` | object | The frontmost regular app. Absent when there is none. |
| `focusedWindowID` | integer | The focused window's ID, when it's eligible for Ruta to move. Absent otherwise, including when its app refuses Accessibility. |
| `windows` | array | Eligible windows on the current Space, front to back. Empty without access. |
| `skippedWindows` | array | Windows Ruta read and left out, with why. Empty without access. |
| `skippedApps` | array | Apps whose windows Ruta didn't read at all, with why. Empty without access. |
| `markedWindowIDs` | array of integers | Marked windows, in the order they were marked. |
| `lastCommand` | object | The most recent command and what came of it. Absent before the first command. |
| `lastLayout` | object | The most recent layout Ruta applied, even if later commands did nothing. Absent until one is applied. |

A window is *eligible* when it's a standard window (not a panel, sheet or popover), on screen in
the current Space, not minimized or full screen, its app isn't hidden, and it isn't Ruta's own.
Ignored apps are still listed: ignoring is a tiling policy, applied when a command runs.

Every window Ruta read is in `windows` or `skippedWindows`, never both: both come from one read,
made the same way a command reads windows. So when a window doesn't tile, look for it in
`skippedWindows`, or for its app in `skippedApps`. Ruta itself and apps that aren't regular
(menu bar extras, background agents) are in neither list: they're dropped before anything is
read.

`skippedWindows` and `skippedApps` were added after version `1` came out. A reader that ignores
keys it doesn't know, as the end-to-end checks do, reads the dump as before, so the version
stayed `1`.

### Rect

`x`, `y`, `width`, `height` (numbers, points).

### Display

| Key | Type | Meaning |
|---|---|---|
| `id` | integer | The `CGDirectDisplayID`. |
| `name` | string | The display's name. |
| `isPrimary` | boolean | Whether it's the primary display, the one that defines the coordinate origin: its `frame` starts at `0, 0`. |
| `frame` | Rect | The whole display. |
| `visibleFrame` | Rect | The display without the menu bar and the Dock. Layouts go inside it, less the configured gaps. |

### App

| Key | Type | Meaning |
|---|---|---|
| `pid` | integer | Process ID. |
| `bundleID` | string | Bundle identifier. Absent for the rare app without one. |
| `name` | string | The app's name. |

### Window

| Key | Type | Meaning |
|---|---|---|
| `id` | integer | The `CGWindowID`. Stable for the window's lifetime; marks and placements use the same number. |
| `app` | App | The app that owns it. |
| `title` | string | The window's title, possibly empty. |
| `frame` | Rect | Where it is now. |
| `isFocused` | boolean | Whether it's the focused window of the frontmost app. |

### Skipped window

App by app, each app's windows in the order Accessibility lists them.

| Key | Type | Meaning |
|---|---|---|
| `app` | App | The app that owns it. |
| `id` | integer | The `CGWindowID`. Absent when the window has no number, or couldn't be read. |
| `title` | string | The window's title, possibly empty. Absent when it couldn't be read. |
| `reason` | string | Why Ruta left it out: one of the reasons below. |
| `failure` | string | For `unreadable`, what Accessibility said, as the `ax` log puts it: `element gone`, `unsupported`, `illegal argument` or `AXError <code>`. Absent otherwise. |

| `reason` | Meaning |
|---|---|
| `notStandardWindow` | A dialog, panel, sheet, popover or floating window: its Accessibility subrole isn't `AXStandardWindow`. |
| `minimized` | In the Dock. |
| `fullScreen` | Full screen, on a Space of its own. |
| `noWindowID` | It has no window number, so Ruta couldn't find it again to move it. |
| `notOnScreen` | Not drawn on the current Space: most often it's on another Space. |
| `noFrame` | It reports no position or size. |
| `unreadable` | Reading it failed, most often because it closed while Ruta was reading it. |

A window that fails several checks shows only the first in this order, the most telling one: a
minimized window is also off screen, but `minimized` is the useful answer.

### Skipped app

Hidden apps first, then apps that couldn't be read, each in the order macOS lists running apps.

| Key | Type | Meaning |
|---|---|---|
| `app` | App | The app. |
| `reason` | string | `hidden`: you hid it (⌘H), so none of its windows are on screen. `unreadable`: Accessibility failed for the whole app. |
| `failure` | string | For `unreadable`, what Accessibility said, as the `ax` log puts it, such as `access denied` (access is allowed for some apps only, and this isn't one of them), `app unresponsive` (it didn't answer in time) or `element gone` (it quit). Absent otherwise. |

### Command (`lastCommand`)

| Key | Type | Meaning |
|---|---|---|
| `command` | string | The command's identifier, as in `ruta-dev://run?command=…` (`snap-left-half`, `tile-all`, …). |
| `parameters` | object | Its parameters, such as `group` (a UUID) or `apps` (comma-separated bundle IDs). Empty for most commands. |
| `outcome` | string | One of the outcomes below. |
| `summary` | string | The outcome in words, as the `layout` log category states it: the reason for `nothingToDo`, and for `applied` how many windows moved, the grid and variant, and each window that didn't move with its failure (`notReported` included). |

| `outcome` | Meaning |
|---|---|
| `applied` | Ruta moved windows. Some may have failed: see `lastLayout`. |
| `markChanged` | The focused window was marked or unmarked. |
| `marksCleared` | Every mark was removed. |
| `nothingToDo` | Nothing to act on, and nothing changed. `summary` says why. |
| `needsAccessibility` | Ruta has no Accessibility access. |
| `accessDenied` | Access is allowed for some apps only, and the app the command was about refuses it. |

### Layout (`lastLayout`)

| Key | Type | Meaning |
|---|---|---|
| `command` | string | The identifier of the command that applied it. |
| `parameters` | object | That command's parameters. |
| `shape` | object | `rows` and `columns` of the grid. Absent for snaps, undo and restore. |
| `variant` | integer | Which variant: `0`, then higher each time the same command is repeated (another arrangement of the grid, or the next size for a snap that cycles). |
| `placements` | array | One per window the plan moves, in the plan's order. |

Each placement:

| Key | Type | Meaning |
|---|---|---|
| `windowID` | integer | The window. |
| `target` | Rect | Where Ruta asked it to go. |
| `actualFrame` | Rect | Where it went. Can differ from `target`: some apps resize in steps (terminals snap to whole character cells) or have a minimum size. Absent if it didn't move. |
| `failure` | string | Why it didn't move: `windowGone`, `notPermitted`, `appUnresponsive`, `notMovable`, `other("…")`, or `notReported`. Absent if it moved. |

`notReported` means the mover returned no outcome at all for a window in the plan. That points
to a bug in Ruta rather than in the app. Nothing says the window moved, so it counts as a failure
like the others: `summary` doesn't count it as moved and names it (`window#3907 notReported`),
and the command alerts as it does for any failure.
