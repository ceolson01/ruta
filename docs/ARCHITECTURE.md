# Ruta architecture

## Modules

```
Ruta.app (App/)                 SwiftUI + AppKit glue. The composition root (AppEnvironment)
 │                              builds concrete adapters and injects them into use cases.
 ├──▶ RutaFeatures              Use cases: CommandDispatcher, ScopeResolver, UndoHistory,
 │                              CycleTracker, MarkedWindows, ConfigController,
 │                              AccessibilityStatus. Main actor. Tested with fakes.
 ├──▶ RutaPlatform              Adapters: Accessibility (AX), NSWorkspace, NSScreen,
 │                              CGEventTap, SMAppService, config file storage.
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
     each. Ctrl+Opt+P opens the app picker instead, which is UI rather than a command.
   - Menu items call the `performCommand` environment action.
   - URLs reach `AppDelegate.application(_:open:)`. `RutaURL` (RutaCore) parses them, using
     each command's stable `identifier` and parameters (`command=snap-left-half`,
     `command=tile-group&group=<UUID>`, …).
2. Every path ends in `CommandDispatcher.submit(_:)`. The dispatcher queues commands and runs
   them strictly one at a time, so two quick presses never interleave their Accessibility
   reads and writes. Commands submitted before it starts (a URL that launched Ruta, say) wait.
3. The command reads fresh state through the ports: `WindowProviding` (frontmost app, focused
   window, eligible windows), `ScreenProviding` (displays). Nothing about windows is cached
   between commands.
4. For tiling, `ScopeResolver` turns the scope (frontmost app, all visible, a group, picked
   apps, marked windows) into windows, a target display and its usable area, after dropping
   ignored apps. Snapping uses the focused window and its display.
5. A pure planner, `SnapPlanner` or `GridPlanner`, built from the current config, returns a
   `LayoutPlan`.
6. `WindowMoving` applies it on `AXActor` and returns an `ApplyReport` with the frames the
   windows actually took. Apps can refuse a size (terminals resize in character steps).
7. The dispatcher remembers what it needs for the next command, and checks each against fresh
   frames (2 pt tolerance) before relying on it:
   - `UndoHistory` keeps the last 20 layouts' previous frames for "Undo Last Layout".
   - `RestoreFrames` keeps each window's frame from before Ruta's current streak of moves.
   - `CycleTracker` lets the same command again cycle to the next variant (a different shape
     or order), but only if the windows are still where the last plan put them.
8. The command ends in a `CommandOutcome` (applied, nothing to do and why, needs
   Accessibility, an app refused). The dispatcher logs it to the `layout` category and
   publishes it from `results()`. `CommandFeedback` (App) acts on its `UserFeedback`: silent,
   a beep, or the Accessibility onboarding window.

The composition root, `AppEnvironment`, creates the adapters and all of the above. `AppDelegate`
owns it, starts it at launch and stops it at quit; `RutaApp` injects the actions and live state
(`ConfigController`, `MarkedWindows`, `AccessibilityStatus`, `HotkeyCatalog`) into every scene
through the environment.

## Events

Ruta never polls. These sources drive everything outside a command:

| Source | Becomes | Used by |
|---|---|---|
| `AXObserver` per app | `SystemEvent.window*` | Marked windows (removal on destroy), drag-to-snap |
| `NSWorkspace` notifications | `SystemEvent.application*`, `.activeSpaceChanged` | Attaching and detaching AX observers, menu state |
| `didChangeScreenParametersNotification` | `SystemEvent.displaysChanged` | Overlays, drag-to-snap zones |
| `com.apple.accessibility.api` + any app activating | `AccessibilityAuthorizing.accessChanges()` (none / some apps / all apps) | Onboarding, command gating |
| `DispatchSource` on `config.json` and its folder | `ConfigStoring.externalChanges()` | Live reload of hand edits |
| `CGEventTap` (listen-only) | mouse down, drag, up | Drag-to-snap |

`SystemEventSource.events()` returns an independent stream per caller, backed by
`AsyncBroadcaster`, so several features can listen at once.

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

- `RutaConfig` → `~/Library/Application Support/Ruta/config.json`. Versioned, tolerant of missing
  keys, saved atomically, reloaded when edited by hand.
- Hotkeys → UserDefaults, through KeyboardShortcuts. Each shortcut is stored under its command's
  identifier (`snap-left-half`), or `tile-group-<UUID>` for a group.
- Launch at login → `SMAppService.mainApp`. The system's login-item list is the source of truth.

## Debugging

Debug builds answer `ruta-dev://debug/dump` by writing everything Ruta sees (displays, windows,
marks, the last command and its outcome) to `~/Library/Logs/Ruta/windows.json`. The dump runs in
the command queue, after any command sent before it. See `docs/debug-dump.md` for the format.

## Why a private API

`_AXUIElementGetWindow` maps an Accessibility element to its `CGWindowID`. It is the only
reliable way to give a window a stable identity, which marked windows, undo and cycling all
need. Window managers such as yabai and AeroSpace use it too. It's declared in one file,
`RutaPlatform/Private/AXPrivate.swift`.
