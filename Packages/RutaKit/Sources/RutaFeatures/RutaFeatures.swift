// RutaFeatures: Ruta's use cases.
//
// This module turns a `RutaCommand`, or a window dragged onto a snap zone,
// into window moves. It depends only on RutaCore: it reads and moves windows
// through the ports (`WindowProviding`, `WindowMoving`, `ScreenProviding`,
// `SystemEventSource`, `AccessibilityAuthorizing`, `ConfigStoring`,
// `LoginItemManaging`, `MouseEventSource`, `WindowHitTesting`, `ReleaseProviding`,
// `UpdateInstalling`), so every use case runs in tests against in-memory fakes.
//
//   Commands/     CommandDispatcher, the one entry point for every command;
//                 the outcomes it reports; CycleTracker for repeat presses;
//                 WindowSnapRequest and SnapDropRules, for a dropped window;
//                 RestoreSizeRequest, for a window dragged away.
//   DragSnap/     DragToSnap and its DragSnapTracker: windows dragged onto
//                 snap zones, and the preview of where they'll go.
//                 SystemTilingCheck, for the Snap Areas notice about macOS's
//                 own tiling.
//   Scopes/       ScopeResolver: which windows a tile command arranges, where;
//                 TargetDisplayRule, the display rule it shares with the picker.
//   History/      UndoHistory and RestoreFrames: what Ruta moved, and from where;
//                 MoveSizing: whether the size a move left is one Ruta chose.
//   Marks/        MarkedWindows, kept current by window-destroyed events.
//   Config/       ConfigController, the owner of the live config.
//   Hotkeys/      GroupShortcutNames: which groups get a hotkey, and when one
//                 may be erased. HotkeyClashes: no two hotkeys share a key
//                 combination. The app does the KeyboardShortcuts calls.
//   Permissions/  AccessibilityStatus, the access level for the UI.
//   LoginItem/    LaunchAtLogin: the "Open at login" setting, its states, and
//                 the switch that registers Ruta with the system.
//   Updates/      SoftwareUpdate: checking for a new version and installing it.
//   Picker/       AppPickerModel and PickableApp: the app picker's rows, filter,
//                 checks and keys. The app draws them and does the AppKit work.
//   Support/      SerialQueue and FrameMatch, shared by the above.
//
// Types here are main-actor isolated by default (see Package.swift): they hold
// state that SwiftUI observes. Slow Accessibility calls happen behind the async
// ports, off the main thread.
