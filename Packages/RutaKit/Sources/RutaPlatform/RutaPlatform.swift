// RutaPlatform: adapters that implement RutaCore's ports with macOS APIs.
//
//   AX/           Accessibility primitives: the AX actor and thread, typed
//                 elements and attributes, and the failures they map to.
//   Private/      The one private API Ruta uses, isolated in one file.
//   Windows/      AXWindowService: reads eligible windows and applies layout plans.
//   Screens/      NSScreen → ScreenLayout, converted to global display coordinates.
//   Events/       AXObserver, NSWorkspace and display notifications as SystemEvents.
//   Input/        The left mouse button (an NSEvent global monitor, never the
//                 keyboard) and the window server's hit test, for drag-to-snap.
//   Permissions/  Accessibility access (none, some apps, all apps), observed
//                 through notifications.
//   Workspace/    Running apps from NSWorkspace, copied into one shared value.
//   Storage/      The config file: loading, saving, and watching for hand edits.
//   LoginItem/    Launch at login, through SMAppService.mainApp.
//   Updates/      The newest release on GitHub, and putting it in place of the
//                 running app. The only networking code in Ruta.
//
// Rules for this module:
// - Convert coordinates at the boundary. Everything returned uses global
//   display coordinates (see `CoordinateConversion`).
// - Accessibility calls are blocking IPC. They run on `AXActor`, never on the
//   main thread. A hung app can't stall Ruta because every call gives up after
//   the process-wide messaging timeout (`AXElement.messagingTimeout`), which
//   `AXActor` sets when its thread starts. Don't set timeouts on other
//   elements: one would cover only that single element object.
// - React to notifications and observers. Never poll or use timers.
