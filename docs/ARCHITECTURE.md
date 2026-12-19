# Ruta architecture

## Modules

```
Ruta.app (App/)                 SwiftUI + AppKit glue. The composition root (AppEnvironment)
 │                              builds concrete adapters and injects them into use cases.
 ├──▶ RutaFeatures              Use cases: CommandDispatcher, ScopeResolver, UndoHistory,
 │                              CycleTracker, MarkedWindows. Main actor. Tested with fakes.
 ├──▶ RutaPlatform              Adapters: Accessibility (AX), NSWorkspace, NSScreen,
 │                              CGEventTap, SMAppService, config file storage.
 └──▶ RutaCore                  Pure value types and algorithms, plus the ports (protocols)
                                the other two layers meet at. No AppKit, no AX, no I/O.
```

RutaFeatures and RutaPlatform each depend only on RutaCore. This is the *ports and adapters*
(hexagonal) pattern: the use cases don't know Accessibility exists, so they can be tested
against in-memory fakes, and the macOS-specific code stays at the edge.

## Following a command

1. A **hotkey** (KeyboardShortcuts), **menu item**, or **`ruta://` URL** becomes a `RutaCommand`,
   for example `.tile(.frontmostApp)`.
2. `CommandDispatcher` asks `ScopeResolver` for the windows. `ScopeResolver` reads them through
   `WindowProviding` (fresh from Accessibility) and filters them to the scope and to the
   focused window's display.
3. `ScreenProviding` returns a `ScreenLayout`; `Display.usableFrame(gaps:)` gives the area.
4. A pure planner, `SnapPlanner` or `GridPlanner`, returns a `LayoutPlan`.
5. `WindowMoving` applies it on `AXActor` and returns an `ApplyReport` with the frames the
   windows actually took. Apps can refuse a size (terminals resize in character steps).
6. `UndoHistory` records the previous frames. `CycleTracker` records the plan, so that pressing
   the same hotkey again cycles to the next variant. Before cycling, it checks that the windows
   are still where the last plan put them.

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
- Hotkeys → UserDefaults, through KeyboardShortcuts.
- Launch at login → `SMAppService.mainApp`. The system's login-item list is the source of truth.

## Why a private API

`_AXUIElementGetWindow` maps an Accessibility element to its `CGWindowID`. It is the only
reliable way to give a window a stable identity, which marked windows, undo and cycling all
need. Window managers such as yabai and AeroSpace use it too. It's declared in one file,
`RutaPlatform/Private/AXPrivate.swift`.
