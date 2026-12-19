// RutaPlatform: adapters that implement RutaCore's ports with macOS APIs.
//
//   AX/           Accessibility: reading and moving other apps' windows.
//   Events/       AXObserver, NSWorkspace and display notifications as SystemEvents.
//   Screens/      NSScreen → ScreenLayout, converted to global display coordinates.
//   Permissions/  Accessibility permission, observed through notifications.
//   Input/        A listen-only event tap for drag-to-snap.
//   LoginItem/    Launch at login through SMAppService.
//   Private/      The one private API Ruta uses, isolated in one file.
//   Support/      Config storage and other shared helpers.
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
