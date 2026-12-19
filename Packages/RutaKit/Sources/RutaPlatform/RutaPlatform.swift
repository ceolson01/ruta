// RutaPlatform: adapters that implement RutaCore's ports with macOS APIs.
//
//   AX/           Accessibility primitives: the AX actor and thread, typed
//                 elements and attributes, and the failures they map to.
//   Private/      The one private API Ruta uses, isolated in one file.
//   Windows/      AXWindowService: reads eligible windows and applies layout plans.
//   Screens/      NSScreen → ScreenLayout, converted to global display coordinates.
//   Events/       AXObserver, NSWorkspace and display notifications as SystemEvents.
//   Permissions/  Accessibility access (none, some apps, all apps), observed
//                 through notifications.
//   Workspace/    Running apps from NSWorkspace, copied into one shared value.
//   Storage/      The config file: loading, saving, and watching for hand edits.
//
// Rules for this module:
// - Convert coordinates at the boundary. Everything returned uses global
//   display coordinates (see `CoordinateConversion`).
// - Accessibility calls are blocking IPC. They run on `AXActor`, never on the
//   main thread. A hung app can't stall Ruta because every call gives up after
//   the process-wide messaging timeout, which the app sets once at launch
//   (`AXElement.configureGlobalMessagingTimeout()`). Never set a timeout on
//   another element: it would cover only that one element object.
// - React to notifications and observers. Never poll or use timers.
