# Ruta architecture

## Modules

```
Ruta.app (App/)                 SwiftUI + AppKit glue. The composition root (AppEnvironment)
 │                              builds concrete adapters and injects them into use cases.
 ├──▶ RutaFeatures              Use cases: CommandDispatcher, ScopeResolver and its
 │                              TargetDisplayRule, UndoHistory, CycleTracker,
 │                              MarkedWindows, ConfigController, AccessibilityStatus,
 │                              GroupShortcutNames, HotkeyClashes, the app picker's
 │                              AppPickerModel, DragToSnap (drag-to-snap and its
 │                              DragSnapTracker, SnapPreview and SystemTilingCheck),
 │                              LaunchAtLogin and SoftwareUpdate.
 │                              Main actor. Tested with fakes.
 ├──▶ RutaPlatform              Adapters: Accessibility (AX), NSWorkspace, NSScreen,
 │                              an NSEvent mouse monitor and window server hit test,
 │                              SMAppService, config file storage, GitHub releases.
 └──▶ RutaCore                  Pure value types and algorithms, plus the ports (protocols)
                                the other two layers meet at. No AppKit, no AX, no I/O.
```

RutaFeatures and RutaPlatform each depend only on RutaCore. This is the *ports and adapters*
(hexagonal) pattern: the use cases don't know Accessibility exists, so they can be tested
against in-memory fakes, and the macOS-specific code stays at the edge.

## Following a command

1. A **hotkey**, a **menu item**, or a **`ruta://run?command=…` URL** becomes a `RutaCommand`,
   for example `.tile(.frontmostApp)`.
   - Hotkeys: `HotkeyCatalog` names one KeyboardShortcuts shortcut per command (plus one per
     saved group), and `HotkeyListener` consumes `KeyboardShortcuts.events(.keyDown, for:)` for
     each. Hotkeys and menu items name what they do with a `UserAction` (App/Commands): a
     command, or `.toggleAppPicker`. Ctrl+Opt+P opens the app picker (or closes it when it's
     open), which is UI rather than a command: it ends in `.tile(.apps(bundleIDs:))` for the
     apps picked. Which
     group gets which default, and when a group's shortcut may be erased, is the tested
     `GroupShortcutNames` policy (RutaFeatures): a shortcut is erased only when the group is
     deleted through `HotkeyCatalog.deleteGroup(_:)`, never because the group vanished from
     the config for a while. `HotkeyClashes` (RutaFeatures) keeps two hotkeys from sharing
     a key combination: the recorders refuse a combination in use, and Restore Defaults
     clears a group shortcut that a default takes back.
   - Menu items call the `performCommand` environment action.
   - URLs reach `AppDelegate.application(_:open:)`. `RutaURL` (RutaCore) parses them, using
     each command's stable `identifier` and parameters (`command=snap-left-half`,
     `command=tile-group&group=<UUID>`, …).
2. Every path ends in `CommandDispatcher.submit(_:)`. The dispatcher queues commands and runs
   them strictly one at a time, so two quick presses never interleave their Accessibility
   reads and writes. Commands submitted before it starts (a URL that launched Ruta, say) wait.
3. The command reads fresh state through the ports: `WindowProviding` (frontmost app, focused
   window, eligible windows), `ScreenProviding` (displays). Nothing about windows is cached
   between commands. A scope that names its apps (the frontmost app, a group, picked apps)
   reads only those apps' windows, so a busy unrelated app can't slow it down.
4. For tiling, `ScopeResolver` turns the scope (frontmost app, all visible, a group, picked
   apps, marked windows) into windows, a target display and its usable area, after dropping
   ignored apps. The target display is `TargetDisplayRule`: the focused window's display, or
   without one the frontmost in-scope window's, and only windows on it are tiled. The app
   picker applies the same rule to the apps it offers, so each row counts exactly the windows
   tiling it moves. Snapping uses the focused window and its display. Snapping a window of an
   ignored app, or tiling an ignored frontmost app, ends in "nothing to do: <app> is ignored".
5. A pure planner, `SnapPlanner` or `GridPlanner`, built from the current config, returns a
   `LayoutPlan`.
6. `WindowMoving` applies it on `AXActor` and returns an `ApplyReport` with the frames the
   windows actually took. Apps can refuse a size (terminals resize in character steps).
7. The dispatcher remembers what it needs for the next command, and checks each against fresh
   frames (2 pt tolerance) before relying on it:
   - `UndoHistory` keeps the last 20 layouts that moved something, with each window's frame
     from before and after. Undo puts back the newest layout that still has windows where Ruta
     left them, and only those windows; the others stay where they are now. A layout whose
     windows have all moved since, or closed with their app, is forgotten. One whose windows
     can't be read right now (minimized, on another Space, an app not responding) is kept
     while its apps run, but doesn't block undoing the layouts before it.
   - `RestoreFrames` keeps each window's frame from before Ruta's current streak of moves.
     The streak ends only when Restore actually moved the window back. Each streak also marks
     whether the size it left the window at is one Ruta chose (`MoveSizing`, passed with every
     move the dispatcher records): snaps that fill part of the screen, drops and grid tiles set
     it; Make Larger and Make Smaller clear it; center and display moves leave it as it was.
     Undo clears it too (`MoveSizing.unknown`): it can't tell whose size it puts back, and
     taking away a size the user chose would be worse than keeping one Ruta chose. Drag-to-snap
     goes by both, through the dispatcher, to give a window dragged away its own size back (see
     Drag-to-snap below).
   - `CycleTracker` lets the same command again cycle to the next variant (a different shape
     or order), but only if the windows are still where the last plan put them.
8. The command ends in a `CommandOutcome` (applied, nothing to do and why, needs
   Accessibility, an app refused). The dispatcher logs it to the `layout` category and
   publishes it from `results()`. `CommandFeedback` (App) acts on its `UserFeedback`: silent,
   a beep, or the Accessibility onboarding window.

The composition root, `AppEnvironment`, creates the adapters and all of the above. `AppDelegate`
owns it, starts it at launch and stops it at quit; `RutaApp` injects the actions and live state
(`ConfigController`, `MarkedWindows`, `AccessibilityStatus`, `HotkeyCatalog`) into every scene
through the environment. A view outside those scenes (SwiftUI hosted in an AppKit panel) must
apply `rutaEnvironment(_:)` itself: reading a value that wasn't injected logs a fault.

## Ports

The protocols in `RutaCore/Ports` are the only way RutaFeatures touches the system. Each has a
RutaPlatform adapter, and an in-memory fake in `Tests/RutaFeaturesTests/Support`.

| Port | Adapter | Used for |
|---|---|---|
| `WindowProviding` | `AXWindowService` | Frontmost app, focused window, eligible windows |
| `WindowMoving` | `AXWindowService` (moves through `AXWindowMover`) | Applying a `LayoutPlan` |
| `ScreenProviding` | `AppKitScreenService` | Displays |
| `SystemEventSource` | `SystemEventMonitor` | Window, application, Space and display events |
| `AccessibilityAuthorizing` | `AccessibilityPermissionMonitor` | Access level and its changes |
| `ConfigStoring` | `FileConfigStore` | Loading, saving and watching `config.json` |
| `LoginItemManaging` | `MainAppLoginItem` | Open at login |
| `ReleaseProviding` | `GitHubReleases` | The newest version, when the user checks for updates |
| `UpdateInstalling` | `AppBundleUpdater` | Replacing the app with a new version |
| `MouseEventSource` | `MouseEventMonitor` | Left button pressed, dragged, released |
| `WindowHitTesting` | `WindowServerHitTest` | Which window is under a point |

## Events

Ruta never polls. These sources drive everything outside a command:

| Source | Becomes | Used by |
|---|---|---|
| `AXObserver` per app | `SystemEvent.window*` | Marked windows (removal on destroy), drag-to-snap |
| `NSWorkspace` notifications | `SystemEvent.application*`, `.activeSpaceChanged` | Attaching and detaching AX observers, menu state, moving onboarding beside System Settings when it activates |
| `didChangeScreenParametersNotification` | `SystemEvent.displaysChanged` | Overlays, drag-to-snap zones |
| `com.apple.accessibility.api` + any app activating | `AccessibilityAuthorizing.accessChanges()` (none / some apps / all apps) | Onboarding, command gating |
| `com.apple.accessibility.api` that leaves Ruta's level unchanged, after asking Finder to confirm (the system's own check lags behind an Override grant while Ruta is in the background) | `AccessibilityAuthorizing.settingsChangesThatMissedRuta()` | Onboarding's "still isn't allowed" state |
| `DispatchSource` on `config.json` and its folder | `ConfigStoring.externalChanges()` | Live reload of hand edits |
| Ruta becoming the active app (the user back from System Settings) | `LaunchAtLogin.refresh()`, `SystemTilingCheck.update(enabled:)` | The Open at login setting, the Snap Areas notice. macOS doesn't announce these changes, so Ruta looks again when the user can have made one |
| `NSEvent` global monitor (left mouse button only, listen-only, installed only while Snap Areas is on and Ruta has access) | `MouseEventSource.events()`: pressed, dragged, released | Drag-to-snap |

`SystemEventSource.events()` returns an independent stream per caller, backed by
`AsyncBroadcaster`, so several features can listen at once.

Drag-to-snap needs no extra permission. An AppKit global monitor sees other apps' mouse
events without one (a `CGEventTap` risks the Input Monitoring prompt), and it never watches
the keyboard. The window a press lands on comes from the window server
(`WindowHitTesting`: its number, owner and bounds); a press only becomes a drag when the AX
observer reports that window moving.

## Drag-to-snap

`DragToSnap` (RutaFeatures) turns a mouse drag into a snap, in five steps.

1. `MouseEventSource` reports the left button. On a press, `WindowHitTesting` names the window
   under it.
2. When `SystemEventSource` reports that window moving, `DragSnapTracker`, a pure state machine,
   decides it is a drag. It reads that one app's windows once to learn whether Ruta may snap it
   and whether its size is still the one at the press (`FrameMatch.reportsSameSize`, half a
   point: the window server's size at the press against Accessibility's, both in whole points),
   and asks `CommandDispatcher.shouldRestoreSize(for:at:)`, with the window's frame at the
   press, whether it has a size to get back.
3. If it has (Ruta snapped or tiled it, it was still where Ruta's latest streak of moves left
   it, at a size Ruta chose, and **Restore size when dragged away** is on), the tracker waits
   until the pointer is 8 pt from the press (`DragSnapTracker.dragAwayDistance`), so a click
   that jitters the window leaves it alone. Then `DragToSnap` hands a `RestoreSizeRequest` to
   `CommandDispatcher.restoreSize(_:isLatestPress:answer:)`, which queues it before returning,
   so it's ahead of the drop that ends the same press, and calls `answer` when the job has run
   (no polling). The dispatcher runs it in its queue like any move: it checks the streak again
   against the frame at the press, reads the window, and, unless the user has pressed again
   since, resizes it with `DragAwayResize` (RutaCore) so the grabbed point stays under the
   pointer. It goes straight to `WindowMoving`, so it's not in `UndoHistory` or
   `RestoreFrames`, and it publishes no result. If the read finds the window another size than
   at the press, it was resized since, most often by an edge during this very press (an app
   that reports the move before the resize lets that pass for a drag): the dispatcher declines
   and remembers the press, even if the user has pressed again since. The answer, a
   `RestoreSizeOutcome`, goes back to the tracker: after Ruta's resize (`resized`) the window's
   resizes are ignored for the rest of the drag; `beingResized` ends the drag at once, preview
   and all; after any other decline (a hotkey moved the window first, say) the next resize is
   the user's and ends the drag. Minimizing or closing the window always ends it.
4. While the pointer is in a zone, `SnapZoneHitTest` (RutaCore) finds the zone, and `DragToSnap`
   publishes a `SnapPreview`. `SnapPreviewController` (App) draws it in a non-activating
   `SnapPreviewPanel`.
5. On release in a zone, `DragToSnap` submits a `WindowSnapRequest` to `CommandDispatcher`, so a
   drop runs like a snap command, with undo. Its `frameBeforeDrag` is the frame at the press, so
   a window that got its size back in step 3 still continues Ruta's streak, and Restore returns
   it to the user's own frame. Let go anywhere else, the window is no longer where the streak
   left it, so Restore has nothing to do. The drop is submitted at once, even while step 3's
   answer is on its way, so it keeps its place in the queue: behind the size request, ahead of a
   hotkey pressed after the release. It carries the press number (`WindowSnapRequest.press`).
   When the press's size request found the window another size than at the press, the
   dispatcher skips the drop (`NothingToDoReason.windowBeingResized`, logged, no beep). The
   verdict comes from the window as the request reads it when it runs, so any change of size
   since the press, up to then, skips the drop: the press's own edge resize, but also a resize
   during a later press, the app resizing the window itself, or a zoom. That's deliberate: the
   change came after the press, and the older drop, applied now, would undo it, so the window
   stays at the user's latest size. Only Ruta's own commands since the press don't count; the
   request declines for those first (the window is no longer where Ruta's streak left it), and
   the drop snaps as usual. The request always runs before its press's drop, so the verdict is
   known in time, and the dispatcher only needs to remember the latest such press. A skipped
   drop never reaches `CycleTracker`, so it doesn't end another hotkey's cycle, but it still
   publishes its result and becomes `lastResult`, so the log and the debug dump show it.

`SnapDropRules` (RutaFeatures) is the one home for what a drop does: which windows it may snap
(an eligible window of an app that isn't ignored) and the frame it gets (the planner's first
variant, with the config's gaps). `DragToSnap` asks it to decide whether to follow a drag and
where the preview goes, and the dispatcher asks it to carry out the drop, so the preview shows
what the drop does.

It runs only while Snap Areas is on and Ruta has access. `SystemTilingCheck` tracks whether
macOS's own drag-to-tile is still on, which would act on the same drags, for the notice in the
Snap Areas tab.

## Menu and Settings

`ActionSection` (App/Commands) is the one list of actions and their groups: halves, quarters,
thirds, size and position, displays, tiling, marked windows, undo. The menu and the Shortcuts
tab both read it, so an action is in the same place in both. Each action is a `UserAction` (a
command, or opening the app picker) and has an `ActionIcon`, a small diagram that
`ActionIcon+Image.swift` draws with Core Graphics (`DiagramCanvas`) into a template `NSImage`,
one bitmap per screen scale, from what the planner does (`SnapEffect`). Saved groups are a submenu of the
tiling section. The Snap Areas tab uses `SnapZoneDiagram` to show the zones where they are on
the screen.

## Coordinates

RutaCore works only in **global display coordinates**: origin at the top-left of the primary
display, y grows downward. Accessibility and Quartz already use this system. AppKit
(`NSScreen.frame`) puts the origin at the bottom-left with y growing upward, so RutaPlatform
converts with `CoordinateConversion` before anything reaches RutaCore.

## Concurrency

| Layer | Isolation |
|---|---|
| RutaCore | Nonisolated, `Sendable` value types |
| RutaFeatures, App | `@MainActor` by default |
| RutaPlatform AX calls | `AXActor`, a global actor on its own serial executor, with a 0.5 s process-wide messaging timeout set when its thread starts |
| RutaPlatform AppKit calls | `@MainActor` |

## Persistence

- `RutaConfig` → `~/Library/Application Support/Ruta/config.json`, or
  `~/Library/Application Support/Ruta Dev/config.json` for Debug builds (Ruta Dev), so
  development never touches the real settings. Versioned, tolerant of missing keys, saved
  atomically, reloaded when edited by hand. `ConfigController` never writes the file before it
  has loaded it: a change made earlier runs again, as written, on top of what it loaded (so a
  change that writes a whole collection writes what it saw then; see its doc). Quitting waits
  for the last save (`applicationShouldTerminate` replies `.terminateLater` until then).
- Hotkeys → UserDefaults, through KeyboardShortcuts. Each shortcut is stored under its command's
  identifier (`snap-left-half`), or `tile-group-<UUID>` for a group.
- Snap Areas (on or off, which zones) → `RutaConfig.snap.snapAreas`, in the same file.
- Open at login → `SMAppService.mainApp`, through `LoginItemManaging`. The system's login-item
  list is the source of truth, so `LaunchAtLogin` reads it back after each change and doesn't
  store its own copy. Ruta and Ruta Dev are separate login items.

## Updates

Nothing checks for updates except the user, from the menu or the About tab. `SoftwareUpdate`
(RutaFeatures) then takes these steps:

1. `GitHubReleases` asks GitHub's API for the latest release. The address is `RutaReleaseFeed` in
   Info.plist. A version newer than the running one is offered.
2. `AppBundleUpdater` downloads its `Ruta.zip` and unpacks it in a temporary folder on the app's
   volume. The new app has to meet the installed one's designated requirement, which is the question
   macOS asks before it lets an app keep its Accessibility permission. It also has to be the version
   offered, so an old release can't be passed off as a new one, and run on this macOS.
3. It swaps the two apps in one step. Until then nothing has changed, so any failure leaves the
   installed app as it was.
4. `AppRelauncher` starts a shell that waits for Ruta to quit and opens the new version. It waits by
   reading a pipe that closes when Ruta is gone, not by checking.

Only a copy signed with the release certificate can update to a release. Ruta Dev and a copy from
`make install` have your own signature, so they find the update and refuse to install it.

## Debugging

Debug builds answer `ruta-dev://debug/dump` by writing everything Ruta sees (displays, windows,
marks, the windows and apps it skipped and why, the last command and its outcome) to `~/Library/Logs/Ruta/windows.json`. The menu's
Debug ▸ Dump Windows writes the same dump through the `dumpWindows` environment action rather
than the URL, because opening Ruta's own URL would bring Ruta to the front and hide the app
the user was in. The dump runs in the command queue, after any command sent before it. See
`docs/debug-dump.md` for the format.

### Signposts

Ruta marks its work with signposts, which Instruments draws on a timeline
(`RutaCore/Support/Signposts.swift`). The dispatcher opens a Points of Interest interval for
each job as it's queued and closes it with the outcome, so the interval covers the time spent
waiting behind a slow job too. Drag-to-snap opens one for each drag. Inside them, RutaPlatform
marks each app's windows read (`AXWindowReader`) or moved (`AXWindowMover`), each window
server list, and each Accessibility notification (`ApplicationObserver`), and drag-to-snap
marks each mouse event. The messages name apps and count windows, never titles. `make profile`
records them: see `docs/PERFORMANCE.md`.

## End-to-end test

`make e2e` (`Scripts/e2e`, a Swift package of its own, apart from RutaKit) tiles a real desktop
with Ruta Dev and checks the result. A small host app opens six windows,
and a second copy of it, under another bundle ID, opens three more, so the checks cover tiling
across two apps. The driver sends Ruta Dev `ruta-dev://` commands and compares the debug dump
with the layout it expects. It waits on
the dump file being replaced, not on timers. `make e2e-test` runs the checks on sample dumps
without a desktop. See `Scripts/e2e/README.md`.

## Why a private API

`_AXUIElementGetWindow` maps an Accessibility element to its `CGWindowID`. It is the only
reliable way to give a window a stable identity, which marked windows, undo and cycling all
need. Window managers such as yabai and AeroSpace use it too. It's declared in one file,
`RutaPlatform/Private/AXPrivate.swift`.
