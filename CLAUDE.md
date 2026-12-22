# Ruta

A macOS menu bar window tiler: hotkey snapping plus a smart grid that tiles
one app's windows, all visible windows, saved app groups, apps picked on the fly, or marked
windows. Swift 6, SwiftUI + AppKit, macOS 26+. See `docs/ARCHITECTURE.md`.

Build things properly: correct abstractions, clear names, doc comments that explain *why*. Never
take a shortcut silently.

## Commands

| Task | Command |
|---|---|
| Unit tests (RutaKit) | `make test` |
| Build the app | `make build` (signed when `Config/Signing.xcconfig` exists; unsigned in worktrees, which is fine for compiling) |
| Format / lint | `make format`, `make lint` (both must be clean before committing) |
| Run Ruta Dev | `make run` (installs it as `/Applications/Ruta Dev.app`, where System Settings' + picker lists it) |
| Regenerate the Xcode project | `make gen` (the `.xcodeproj` is generated and gitignored; edit `project.yml`) |
| Build the download | `make release` (signs with the release certificate, never your team's; `docs/RELEASING.md`) |
| Preview the website | `make site`, then open `.build/site/index.html` (source in `site/`, deployed on push to `main`) |
| Profile Ruta Dev | `make profile` (records 30 s in Instruments while you use it; `docs/PERFORMANCE.md`) |

Xcode 27.3 is installed, so `#Preview`, `@Entry` and other Xcode macros are available. Prefer them
over hand-written equivalents. Every change to `App/` must pass `make build`.

## Architecture rules

- **Dependency direction:** `App → {RutaFeatures, RutaPlatform} → RutaCore`. RutaFeatures and
  RutaPlatform never import each other. Only the app target's `AppEnvironment` (the composition
  root) creates concrete adapters and hands them to use cases.
- **RutaCore is pure.** No AppKit, no ApplicationServices/Accessibility, no file or network I/O.
  Value types, algorithms, and the port protocols. Everything is `Sendable`.
- **Ports and adapters.** RutaFeatures talks to the system only through RutaCore's ports
  (`WindowProviding`, `WindowMoving`, `ScreenProviding`, `SystemEventSource`,
  `AccessibilityAuthorizing`, `ConfigStoring`, `LoginItemManaging`, `MouseEventSource`,
  `WindowHitTesting`, `ReleaseProviding`, `UpdateInstalling`). RutaPlatform implements them.
- **No singletons** outside the composition root. Pass dependencies in through initializers.
- **One coordinate system.** RutaCore and RutaFeatures only see *global display coordinates*:
  origin at the top-left of the primary display, y grows downward (what Accessibility and
  Quartz use). RutaPlatform converts AppKit rects and points with `CoordinateConversion` at the
  boundary.
- **Planners are pure functions** that return a `LayoutPlan`. Applying it is a separate step.

## Event-driven: no polling, ever

Ruta reacts to events. Never use `Timer`, `DispatchSourceTimer`, `Task.sleep` loops,
`asyncAfter` retries, or periodic re-checks to discover state. Approved sources:
hotkeys (KeyboardShortcuts), `AXObserver` notifications, `NSWorkspace` notifications,
`NSApplication.didChangeScreenParametersNotification`, the `com.apple.accessibility.api`
distributed notification plus a re-check when any app activates, `DispatchSource` file-system
watches, a mouse-only `NSEvent` global monitor (left button down, dragged and up, for
drag-to-snap; never keyboard events), and user actions. Window state is read fresh from Accessibility when a
command runs. AX is the source of truth, so don't cache window state between commands.
If something truly seems to need polling, stop and explain why in your report instead of
adding it.

## Privacy promise

Onboarding tells users, in plain words, what Ruta does with Accessibility access
(`App/Onboarding/OnboardingPrivacyNote.swift`). Keep every claim there true:

- Ruta reads only window attributes (position, size, title, role, minimized and focused
  state), never what's inside windows.
- It never monitors typing: hotkeys are system hotkeys. The only input it watches is the left
  mouse button, while Snap Areas is on, to see a window being dragged.
- It goes online only when the user checks for updates or installs one, and sends nothing about
  them or their Mac. The networking code is all in `Sources/RutaPlatform/Updates`.

A change that breaks one of these (reading another AX attribute, a keyboard event tap, any other
network call) must update that copy, the README, `docs/PERMISSION.md` and `site/index.html` in the
same commit.

## Concurrency

- Swift 6 language mode with complete checking. No `@unchecked Sendable` or `nonisolated(unsafe)`
  without a comment proving it's safe.
- RutaCore: nonisolated `Sendable` value types.
- RutaFeatures and the app target: main actor by default (`defaultIsolation(MainActor.self)`).
- RutaPlatform: Accessibility calls are blocking IPC. They run on `AXActor`, never on the main
  thread, with a messaging timeout. AppKit types (`NSScreen`, `NSWorkspace`, `NSPanel`) stay on
  the main actor.
- Multi-listener events use `AsyncBroadcaster` (RutaCore/Support).

## Code style

- `make format` and `make lint` must pass. No force unwraps, force `try`, or implicitly
  unwrapped optionals outside tests.
- Doc comments on every public type and member: say what it is for and any non-obvious why.
- Typed errors (`throws(SomeError)`) where callers handle specific cases.
- Log with `Logger.ruta(.category)`, never `print`. Window titles can be private: log them with
  `privacy: .private`.
- Mark work that takes time (Accessibility calls, anything done per event) with a signpost:
  `OSSignposter.rutaPointsOfInterest` for what the user waits on, `OSSignposter.ruta(.category)`
  for the steps inside (`RutaCore/Support/Signposts.swift`). Signpost messages are public: never
  put a window title in one.

## Tests

- Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest.
- Every change to RutaCore or RutaFeatures comes with tests. RutaFeatures tests use in-memory
  fakes of the ports, never real Accessibility.
- `make test` must never need Accessibility permission, a display, or Xcode.

## Working in parallel (agent waves)

- Each implementer works in its own git worktree, commits to its own branch (`wN/<slice>`), and
  edits only the files its slice owns. Shared contracts: `Sources/RutaCore/{Model,Ports,Commands,
  Support,Geometry}`, the Accessibility primitives in `Sources/RutaPlatform/{AX,Private}`
  (`AXActor`, `AXElement`, `AXAttribute`, `AXFailure`, `windowID()`), `Package.swift`,
  `project.yml`, `Makefile` and this file. Don't change them. If a contract is wrong or missing
  something, add what you need in a new file in your slice (an extension, say) and call out the
  contract problem in your report.
- Commit messages: imperative subject under 72 characters, then a body explaining why.
