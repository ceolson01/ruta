# Learning Swift and macOS from Ruta

A tour of the ideas this code uses, for reading it with no Swift background. Each topic says
what the idea is, why Ruta uses it, and where to read it. Paths are from the repo root. The
Swift code lives in `Packages/RutaKit/Sources` and `App/`, and its tests in
`Packages/RutaKit/Tests`. Below, `Sources/` and `Tests/` mean those two folders.

The topics build on each other, so read them in order. A suggested path through the code is at
the end.

## 1. Value types, enums and typed throws

**What.** Swift's `struct` and `enum` are copied when passed around, so nothing changes under
you. An enum case can carry data ("associated values"), which lets one type say "one of these
shapes, each with its own details". A function can declare which error type it throws
(`throws(SomeError)`), so callers handle each case and the compiler checks they did.

**Why.** Ruta's core is plain values: a window is a snapshot, a layout is a plan, a command is
an enum. Nothing shares mutable state, so the logic is easy to test and reason about. Typed
throws make "what can go wrong here" part of the signature.

**Read.**
- `Sources/RutaCore/Commands/RutaCommand.swift`: `RutaCommand` and `TileScope`, enums with
  associated values (`.snap(SnapAction)`, `.tile(.group(id))`).
- `Sources/RutaCore/Model/WindowSnapshot.swift`, `LayoutPlan.swift`: value types.
- `Sources/RutaCore/Snap/SnapPlanner.swift`: a pure function from values to a `LayoutPlan`.
- Typed throws: `ConfigDecodingError` (`Sources/RutaCore/Config/ConfigMigration.swift`),
  `WindowQueryError` (`Ports/WindowPorts.swift`), `LoginItemError` (`Ports/LoginItemPorts.swift`)
  and `CommandParseError` (`Commands/RutaCommand+Identifier.swift`).

## 2. Ports and adapters, and the composition root

**What.** A "port" is a protocol: a list of what a collaborator can do, with no hint of how.
An "adapter" is a type that implements it for real. The "composition root" is the one place
that creates the real adapters and hands them to the code that needs them.

**Why.** The use cases never import AppKit or Accessibility, so they run in tests against
fakes, with no permission and no screen. The macOS-specific code stays at the edge.
Dependencies are passed in through initializers, never reached through globals.

**Read.**
- `Sources/RutaCore/Ports/WindowPorts.swift`, `EventPorts.swift`, `PointerPorts.swift`,
  `LoginItemPorts.swift`, `UpdatePorts.swift`: the ports (`WindowProviding`, `WindowMoving`,
  `SystemEventSource`, `ConfigStoring`, `LoginItemManaging`, `MouseEventSource`,
  `WindowHitTesting`, `ReleaseProviding`, `UpdateInstalling`).
- `Sources/RutaPlatform/Windows/AXWindowService.swift`: an adapter for `WindowProviding`.
- `Sources/RutaPlatform/LoginItem/MainAppLoginItem.swift`: a small adapter for
  `LoginItemManaging`.
- `App/AppEnvironment.swift`: the composition root.
- The three modules and their one-way dependencies are declared in
  `Packages/RutaKit/Package.swift`. `docs/ARCHITECTURE.md` has the picture.

## 3. Swift 6 strict concurrency

**What.** Swift 6 checks at compile time that data isn't touched from two threads at once.
An `actor` owns its state and runs one job at a time. `@MainActor` means "runs on the main
thread", where UI code must run. `Sendable` marks a type that is safe to hand to another
thread: value types usually are. "Default isolation" makes a whole module `@MainActor` unless
a type says otherwise, so you write less annotation.

**Why.** A window manager waits on other apps and reacts to events from several threads.
Ruta keeps the pure core `Sendable` and nonisolated, puts use cases and UI on the main actor,
and gives blocking Accessibility calls their own actor so they never freeze the menu.

**Read.**
- `Packages/RutaKit/Package.swift`: `.defaultIsolation(MainActor.self)` on RutaFeatures, and
  the upcoming-feature flags with a comment on each.
- `Config/Shared.xcconfig`: the same settings for the app target
  (`SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_STRICT_CONCURRENCY`).
- `Sources/RutaFeatures/Commands/CommandDispatcher.swift` and `Support/SerialQueue.swift`: main
  actor code that runs commands strictly one at a time, in one queue with the other jobs that
  move windows (a window dropped on a snap zone, a window dragged away getting its size back).
  `restoreSize(_:isLatestPress:answer:)` queues its job and returns at once, and the job calls
  `answer` when it has run, so nothing polls for it. It isn't `async` because the order matters:
  the request reads the window, and finds out whether it was resized since the press (by an edge
  during the press, most often), which the drop that ends the press relies on ("A drop that was
  a resize" in the dispatcher). Calling an `async` function from drag-to-snap's synchronous
  event handling takes a `Task`, which starts only later, and the drop made a moment after could
  reach the queue first. `DispatcherRestoreSizeTests.swift` turns the answer back into a value
  to await with `withCheckedContinuation`.
- `Sources/RutaPlatform/LoginItem/MainAppLoginItem.swift` shows `@concurrent`, which runs a
  function off the caller's actor. `register()` waits on a system service (XPC), which holds
  a thread from Swift's shared pool while it waits. That's fine for one call that happens
  rarely. Accessibility calls are frequent and each can block up to its timeout, so they get a thread
  of their own (`AXActor`, below).
- The concurrency table in `docs/ARCHITECTURE.md`.

## 4. The custom global actor `AXActor`

**What.** A global actor is an actor you can attach to any function or type with an attribute
(`@AXActor`), like `@MainActor`. Each actor runs its jobs on an executor. Ruta's `AXActor`
supplies its own executor: a dedicated thread running a run loop.

**Why.** Accessibility calls are blocking IPC to other apps. On the main thread they would
freeze the UI; on Swift's shared thread pool they would starve other work. A thread of its own
fixes both, and since `AXObserver` delivers its callbacks through a run loop, the same thread
receives them, already inside the actor.

**Read.**
- `Sources/RutaPlatform/AX/AXActor.swift`: the actor, its `RunLoopThreadExecutor`, and the
  messaging timeout set when the thread starts.
- `Sources/RutaPlatform/AX/AXElement.swift`, `AXAttribute.swift`, `AXFailure.swift`: the
  Accessibility primitives that must run on it.
- `Tests/RutaPlatformTests/AXActorTests.swift`: how its behaviour is tested.

## 5. AsyncStream and AsyncBroadcaster

**What.** An `AsyncStream` delivers values over time, and you read it with `for await`. It
allows one reader. `AsyncBroadcaster` is Ruta's small type that hands each listener its own
stream, so several features can listen to the same source.

**Why.** Ruta never polls. Everything outside a command is an event: a window moved, an app
launched, the config file changed. Ports expose them as streams (`events()`,
`accessChanges()`, `externalChanges()`), and the fakes in tests simply push values in.

**Read.**
- `Sources/RutaCore/Support/AsyncBroadcaster.swift`, and its test in
  `Tests/RutaCoreTests/AsyncBroadcasterTests.swift`.
- `Sources/RutaCore/Ports/EventPorts.swift`: `SystemEventSource.events()`.
- `Sources/RutaPlatform/Events/SystemEventMonitor.swift`: the adapter that merges sources.
- `Sources/RutaFeatures/DragSnap/DragToSnap.swift`: a `for await` loop over mouse and window
  events.
- `Tests/RutaFeaturesTests/Support/FakePorts.swift`: a `FakeEventSource` built on the same
  broadcaster.

## 6. @Observable, the SwiftUI environment and @Entry

**What.** `@Observable` on a class makes SwiftUI redraw any view that read one of its
properties when that property changes. The environment passes values down the view tree
without threading them through every initializer: a class goes in with `.environment(model)`
and comes out with `@Environment(Model.self)`. `@Entry` declares a custom environment value
in one line.

**Why.** Menu items, settings tabs and onboarding all show live state: access, marked windows,
config, the login item. Making the models `@Observable` keeps them free of UI code, and the
environment keeps views free of wiring.

**Read.**
- `Sources/RutaFeatures/Config/ConfigController.swift`, `Marks/MarkedWindows.swift`,
  `Permissions/AccessibilityStatus.swift`, `LoginItem/LaunchAtLogin.swift`: `@Observable`
  models.
- `App/Environment/FeatureEnvironment.swift`: how the models and actions get injected, and the
  header comment on why models have no default value.
- `App/Commands/CommandEnvironment.swift`: `@Entry` values such as `performCommand`.
- `App/Settings/General/ConfigController+Binding.swift`: turning a config property into a
  SwiftUI binding.

## 7. Codable config and its migration

**What.** `Codable` lets Swift turn a type into JSON and back with little code. A schema
version in the file, plus one upgrade step per version, lets old files keep loading after the
format changes.

**Why.** Settings live in a JSON file the user may edit by hand, and the file outlives any
one build. Ruta decodes tolerantly (missing keys get defaults), saves atomically, and reloads
when the file changes on disk.

**Read.**
- `Sources/RutaCore/Config/RutaConfig.swift`, `SnapOptions.swift`, `GridOptions.swift`: the
  shape, with `SnapZone`'s raw values noted as "don't change once shipped".
- `Sources/RutaCore/Config/ConfigCodec.swift`, `ConfigDecoding.swift`, `ConfigMigration.swift`,
  `ConfigFallback.swift`: decoding, migration steps, and what happens to a broken file.
- `Sources/RutaPlatform/Storage/FileConfigStore.swift` and `FileSystemWatch.swift`: writing the
  file and watching it.
- Tests: `Tests/RutaCoreTests/ConfigTests.swift`, `ConfigFallbackTests.swift`.

## 8. Swift Testing and fakes

**What.** Swift Testing is Apple's test framework: `@Suite` groups tests, `@Test` marks one,
`#expect` checks a condition. A "fake" is a simple stand-in that implements a port in memory,
and that the test can drive by hand.

**Why.** Because use cases depend on ports, a test can build a desktop of fake windows, send
a command, and check the plan. `make test` therefore needs no Accessibility permission and no
display.

**Read.**
- `Tests/RutaCoreTests/GridPlanTests.swift`, `SnapPlannerWindowTests.swift`: pure tests.
- `Tests/RutaFeaturesTests/Support/FakeDesktop.swift`, `FakePorts.swift`, `FakePointer.swift`,
  `FakeLoginItem.swift`, `DispatcherHarness.swift`: the fakes and the harness.
- `Tests/RutaFeaturesTests/DispatcherSnapTests.swift`, `DragToSnapTests.swift`,
  `SnapDropRulesTests.swift`, `LaunchAtLoginTests.swift`: use cases against the fakes.
- `Scripts/e2e` goes the other way: a real desktop, run with `make e2e`, with two host apps
  so the checks span two apps. Its README explains it.

## 9. AppKit interop

**What.** SwiftUI covers most of the UI, but some things need AppKit, the older framework.
`@NSApplicationDelegateAdaptor` attaches an `NSApplicationDelegate` to a SwiftUI app, for
launch, quit and URL events. `NSPanel` is a window with finer control, such as floating
without taking focus. An event monitor (`NSEvent.addGlobalMonitorForEvents`) gets a copy of
events that happen in other apps.

**Why.** The app picker and the snap preview are panels that must appear over other apps'
windows without stealing focus. Drag-to-snap needs to see the mouse in other apps. A global
monitor does that without any new permission, and it can't change or swallow an event.

**Read.**
- `App/RutaApp.swift` and `App/AppDelegate.swift`: the adaptor, and `application(_:open:)` for
  `ruta://` URLs.
- `App/Overlays/AppPicker/AppPickerPanel.swift`, `App/Overlays/SnapPreview/SnapPreviewPanel.swift`:
  `NSPanel` subclasses, with `SnapPreviewController.swift` and `AppPickerController.swift`
  showing them.
- `Sources/RutaPlatform/Input/MouseEventMonitor.swift`: the global monitor, and why not an
  event tap.
- `Sources/RutaPlatform/Input/WindowServerHitTest.swift`: asking the window server which
  window is under a point.

## 10. The Accessibility API: AXUIElement, AXObserver and run loops

**What.** `AXUIElement` is a handle to something in another app's interface: an app, a window.
You read attributes (position, size, title) and set some of them (to move a window). An
`AXObserver` tells you when something changes (a window moved, closed). Its notifications
arrive through a run loop source: a queue a thread must be running a loop to service.

**Why.** It is the only supported way to move other apps' windows. macOS asks the user to
allow it, and Ruta reads only window attributes (see the privacy promise in `CLAUDE.md`). One
private function, `_AXUIElementGetWindow`, gives windows a stable ID.

**Read.**
- `Sources/RutaPlatform/AX/AXElement.swift`, `AXAttribute.swift`: thin wrappers.
- `Sources/RutaPlatform/Windows/AXWindowReader.swift`, `AXWindowMover.swift`: reading and
  moving windows. `AXWindowReader` also keeps the windows it skipped and why, which the debug
  dump lists (`docs/debug-dump.md`).
- `Sources/RutaPlatform/Events/ApplicationObserver.swift`, `ApplicationObserverPool.swift`,
  `WindowTracker.swift`: one observer per app, and keeping them attached as apps come and go.
- `Sources/RutaPlatform/Private/AXPrivate.swift`: the private declaration.
- `Sources/RutaPlatform/Permissions/AccessibilityPermissionMonitor.swift`: noticing when the
  user grants or revokes access.

## 11. SwiftUI scenes: MenuBarExtra, Window, Settings

**What.** A SwiftUI app is a list of scenes. `MenuBarExtra` is an icon in the menu bar with a
menu. `Window` is a window you open by ID. `Settings` is the Settings window, opened with
Cmd+,.

**Why.** Ruta lives in the menu bar (`LSUIElement` in `App/Info.plist` hides it from the Dock).
It has no main window: the menu, Settings and the welcome window are three scenes.

**Read.**
- `App/RutaApp.swift`: all three scenes, and how the icon can be hidden by a config setting.
- `App/MenuBar/MenuBarContent.swift`, `ActionMenuSection.swift`, and
  `App/Commands/ActionSection.swift`: the menu, built from one list of sections that Settings
  reuses.
- `App/Settings/SettingsView.swift`, `SettingsTab.swift`: the tabs.
- `App/Onboarding/OnboardingWindow.swift`: the `Window` scene.
- `App/Commands/UserAction.swift`: what a menu item, hotkey or Settings row does: a command, or
  opening the app picker.
- `App/Design/ActionIcon.swift`, `ActionIcon+Image.swift`, `DiagramCanvas.swift`: the diagrams
  beside menu items, drawn with Core Graphics into a template image, one bitmap per screen
  scale (`ActionIcon+Image.swift`).

## 12. XcodeGen and SwiftPM

**What.** Swift Package Manager (SwiftPM) builds packages described by a `Package.swift`.
XcodeGen writes the Xcode project from a `project.yml`, so the project file isn't committed
and can't drift.

**Why.** Nearly all of Ruta's code is a package, `RutaKit`, with three modules whose imports
the compiler enforces. `make test` runs it with `swift test` and needs no Xcode project. The
app target is a thin shell on top, generated from `project.yml`.

**Read.**
- `Packages/RutaKit/Package.swift`: targets, dependencies, test targets.
- `project.yml`: the app target, its dependencies, and the synced `App` folder.
- `Config/Shared.xcconfig`, `Debug.xcconfig`, `Release.xcconfig`: build settings as plain text.
- `Makefile`: every task (`make help`). `Scripts/e2e/Package.swift` is a second, separate
  package.

## 13. os.Logger, signposts, and reading logs with /usr/bin/log

**What.** `os.Logger` is Apple's logging API. Messages carry a subsystem and a category, and
are filtered when you read them. Values interpolated into a message are redacted as `<private>`
unless marked `privacy: .public`.

**Why.** Ruta shows no UI when something goes wrong in the background, so logs are how you see
it. Window titles can be private, so they are logged with `privacy: .private`.

**Read.**
- `Sources/RutaCore/Support/Logging.swift`: `Logger.ruta(.ax)` and the categories.
- `docs/PERMISSION.md`, "If it doesn't work": the commands to read them.

Read logs with the full path, `/usr/bin/log`, because a shell profile can define its own `log`:

```sh
/usr/bin/log stream --level info --predicate 'subsystem BEGINSWITH "com.curtisolson.Ruta"'
/usr/bin/log stream --level info --predicate 'subsystem == "com.curtisolson.Ruta.dev" && category == "hotkeys"'
```

`log stream` hides info and debug messages unless you ask. Ruta logs what happened (command
outcomes, drag-to-snap drops, monitors starting) at info, why a window was skipped at debug
(`--level debug`), and problems at error. For `log show`, add `--info` or `--debug`.

**Signposts** are the logger's sibling for timing. `OSSignposter.beginInterval` and
`endInterval` mark where a piece of work starts and ends, and Instruments draws each interval
on a timeline. They cost next to nothing until something records them: the system checks
first, and doesn't even format the message otherwise.

- `Sources/RutaCore/Support/Signposts.swift`: `OSSignposter.rutaPointsOfInterest`,
  `OSSignposter.ruta(.ax)`, and `withInterval`, a helper that closes an interval with what the
  work found ("2 eligible, 0 skipped").
- `Sources/RutaFeatures/Commands/CommandDispatcher.swift`, `enqueue(_:)` and `run(_:)`: an
  interval that spans `await`s. It opens as a job is queued and closes when it's done, so it
  needs an ID of its own (`makeSignpostID()`) to keep overlapping jobs apart.
- `make profile` records them, and `docs/PERFORMANCE.md` says what to look for.

## 14. Code signing and privacy permissions

**What.** macOS identifies an app by its code signature, and keeps privacy permissions
(Accessibility, for one) against that identity. An app signed with a stable certificate keeps
its permission across rebuilds. An ad-hoc signed one gets a new identity each build and loses
it. The App Sandbox limits what an app can touch, and Hardened Runtime limits what code it can
run.

**Why.** Ruta must move other apps' windows, which the sandbox forbids, so it runs unsandboxed
with Hardened Runtime on. You sign with your own team so that the Accessibility permission you
grant once survives `make run`. Ruta and Ruta Dev have different bundle IDs, so macOS treats
them as separate apps and each needs its own permission.

**Read.**
- `Config/Signing.xcconfig.example`: why signing matters here, and how to find your team ID.
- `App/Ruta.entitlements`: the sandbox is off, with the reason.
- `Config/Shared.xcconfig`, `Debug.xcconfig`, `Release.xcconfig`: signing and bundle IDs.
- `Sources/RutaPlatform/Permissions/AccessibilityTrustAPI.swift` and
  `App/Onboarding/OnboardingPrivacyNote.swift`: asking for the permission and saying what it
  means.
- `docs/PERMISSION.md`: the steps.

## A reading order

1. **The values.** `Sources/RutaCore/Commands/RutaCommand.swift`, `Model/`, then
   `Snap/SnapAction.swift` and `Snap/SnapPlanner.swift`. A command, a window, a plan.
2. **The ports.** `Sources/RutaCore/Ports/`, then `Support/AsyncBroadcaster.swift`.
3. **A use case with its tests.** `Sources/RutaFeatures/Commands/CommandDispatcher.swift`, next
   to `Tests/RutaFeaturesTests/DispatcherSnapTests.swift` and
   `Support/FakeDesktop.swift`.
4. **Observable state.** `Sources/RutaFeatures/Marks/MarkedWindows.swift`, then
   `LoginItem/LaunchAtLogin.swift` and its test.
5. **The package and its settings.** `Packages/RutaKit/Package.swift`, `project.yml`,
   `Config/Shared.xcconfig`.
6. **The app shell.** `App/RutaApp.swift`, `AppDelegate.swift`, `AppEnvironment.swift`,
   `Environment/FeatureEnvironment.swift`, then `MenuBar/MenuBarContent.swift`.
7. **The macOS edge.** `Sources/RutaPlatform/AX/AXActor.swift`, `AXElement.swift`,
   `Windows/AXWindowService.swift`, then `Events/ApplicationObserver.swift`.
8. **A feature end to end.** Drag-to-snap:
   `Sources/RutaPlatform/Input/MouseEventMonitor.swift`,
   `Sources/RutaFeatures/DragSnap/DragSnapTracker.swift`, `DragToSnap.swift`,
   `Sources/RutaFeatures/Commands/SnapDropRules.swift` (the rule the preview and the drop
   share), `RestoreSizeRequest.swift` with `Sources/RutaCore/Snap/DragAwayResize.swift` (a
   window dragged away getting its own size back, once the pointer is a few points from the
   press; `RestoreSizeOutcome`, in the same file, is how a press that was a resize by an edge,
   or a window resized since its press, gets caught before its drop undoes the resize),
   `Sources/RutaFeatures/History/RestoreFrames.swift` and `MoveSizing.swift` (only a size Ruta
   chose, not one from Make Larger or Smaller, is given back), `App/Overlays/SnapPreview/`.
9. **Config.** `Sources/RutaCore/Config/` and `Sources/RutaPlatform/Storage/`.
10. **Signing and onboarding.** `Config/Signing.xcconfig.example`, `App/Onboarding/`.

When something is unclear, the doc comment on the type usually says why it exists.
`docs/ARCHITECTURE.md` shows how a command travels through all of this.
