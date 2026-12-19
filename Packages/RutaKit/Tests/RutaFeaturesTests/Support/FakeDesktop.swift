import CoreGraphics
import RutaCore
import Synchronization

/// An in-memory desktop: windows, apps, displays and Accessibility access,
/// behind the same ports the real Accessibility and AppKit adapters implement.
///
/// It follows the ports' documented behavior: no access throws or fails
/// everything; an app that refuses access is skipped when listing windows,
/// throws when it owns the focused window, and fails its moves; a window on
/// another Space isn't eligible and can't be moved. Apps keep running when
/// their windows close, until they quit. It records every call, so tests can
/// check what a command read and in what order.
nonisolated final class FakeDesktop: WindowProviding, WindowMoving, ScreenProviding {
    /// A window on the fake desktop.
    struct Window: Sendable {
        var id: WindowID
        var app: RunningApplication
        var frame: CGRect
        var title: String

        init(_ id: UInt32, _ app: RunningApplication, at frame: CGRect) {
            self.id = WindowID(rawValue: id)
            self.app = app
            self.frame = frame
            title = "\(app.name) \(id)"
        }
    }

    /// One call through a port.
    enum Call: Hashable, Sendable {
        case frontmostApplication
        case focusedWindow
        case eligibleWindows(Set<ProcessID>?)
        case currentLayout
        case applyStarted([WindowID])
        case applyFinished

        /// Whether this call reads state, as opposed to moving windows.
        var isRead: Bool {
            switch self {
            case .frontmostApplication, .focusedWindow, .eligibleWindows, .currentLayout: true
            case .applyStarted, .applyFinished: false
            }
        }
    }

    private struct State {
        var access = AccessibilityAccess.allApps
        var refusingApps: Set<ProcessID> = []
        /// The running apps, in the order they first appear.
        var apps: [RunningApplication] = []
        var frontmost: RunningApplication?
        /// Front to back.
        var windows: [Window] = []
        var focusedID: WindowID?
        var layout: ScreenLayout
        var unmovable: Set<WindowID> = []
        /// Windows on a Space other than the current one.
        var onOtherSpace: Set<WindowID> = []
        /// What an app does to the frame it's asked to take, like a terminal
        /// rounding its size to whole character cells.
        var adjust: @Sendable (CGRect) -> CGRect = { $0 }
        var calls: [Call] = []
        var isHoldingMoves = false
        var heldMoves: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let applyStarts = AsyncBroadcaster<Void>()

    /// A desktop with `windows` (front to back) on `displays`. The first
    /// window's app is in front, and that window is focused.
    init(displays: [Display] = [Fixtures.mainDisplay], windows: [Window] = []) {
        var state = State(layout: ScreenLayout(displays: displays))
        state.windows = windows
        var seen = Set<ProcessID>()
        state.apps = windows.map(\.app).filter { seen.insert($0.pid).inserted }
        state.frontmost = windows.first?.app
        state.focusedID = windows.first?.id
        self.state = Mutex(state)
    }

    // MARK: Arranging the desktop

    /// Brings `id` to the front, with its app, and focuses it.
    func focus(_ id: UInt32) {
        state.withLock { state in
            guard let index = state.windows.firstIndex(where: { $0.id.rawValue == id }) else { return }
            let window = state.windows.remove(at: index)
            state.windows.insert(window, at: 0)
            state.frontmost = window.app
            state.focusedID = window.id
        }
    }

    /// Makes `app` frontmost with no focused window.
    func activateWithoutFocus(_ app: RunningApplication?) {
        state.withLock { state in
            state.frontmost = app
            state.focusedID = nil
        }
    }

    /// Moves `id` the way a person dragging it would.
    func move(_ id: UInt32, to frame: CGRect) {
        state.withLock { state in
            guard let index = state.windows.firstIndex(where: { $0.id.rawValue == id }) else { return }
            state.windows[index].frame = frame
        }
    }

    /// Closes `id`. Its app keeps running.
    func close(_ id: UInt32) {
        state.withLock { state in
            state.windows.removeAll { $0.id.rawValue == id }
            if state.focusedID?.rawValue == id { state.focusedID = nil }
        }
    }

    /// Quits `app`, closing its windows.
    func quit(_ app: RunningApplication) {
        state.withLock { state in
            state.apps.removeAll { $0.pid == app.pid }
            state.windows.removeAll { $0.app.pid == app.pid }
            if state.frontmost?.pid == app.pid {
                state.frontmost = nil
                state.focusedID = nil
            }
        }
    }

    /// Sends `id` to another Space, as if the user switched away from it.
    func moveToOtherSpace(_ id: UInt32) {
        state.withLock { _ = $0.onOtherSpace.insert(WindowID(rawValue: id)) }
    }

    /// Brings `id` back to the current Space.
    func returnFromOtherSpace(_ id: UInt32) {
        state.withLock { _ = $0.onOtherSpace.remove(WindowID(rawValue: id)) }
    }

    func setAccess(_ access: AccessibilityAccess, refusing apps: Set<ProcessID> = []) {
        state.withLock { state in
            state.access = access
            state.refusingApps = apps
        }
    }

    func makeUnmovable(_ id: UInt32) {
        state.withLock { _ = $0.unmovable.insert(WindowID(rawValue: id)) }
    }

    /// Lets `id` move again, as when its app stops being busy.
    func makeMovable(_ id: UInt32) {
        state.withLock { _ = $0.unmovable.remove(WindowID(rawValue: id)) }
    }

    func adjustFrames(_ adjust: @escaping @Sendable (CGRect) -> CGRect) {
        state.withLock { $0.adjust = adjust }
    }

    // MARK: Inspecting

    /// `id`'s frame now, or nil if it's closed.
    func frame(of id: UInt32) -> CGRect? {
        state.withLock { state in state.windows.first { $0.id.rawValue == id }?.frame }
    }

    /// Every call so far, in order.
    var calls: [Call] {
        state.withLock { $0.calls }
    }

    // MARK: Holding moves

    /// From now on, every apply waits at its start until ``releaseMoves()``.
    func holdMoves() {
        state.withLock { $0.isHoldingMoves = true }
    }

    /// Lets every waiting apply continue, and stops holding new ones.
    func releaseMoves() {
        let held = state.withLock { state in
            state.isHoldingMoves = false
            defer { state.heldMoves = [] }
            return state.heldMoves
        }
        for move in held {
            move.resume()
        }
    }

    /// A stream that yields each time an apply starts.
    func applyStartEvents() -> AsyncStream<Void> {
        applyStarts.stream()
    }

    // MARK: WindowProviding

    func frontmostApplication() async -> RunningApplication? {
        state.withLock { state in
            state.calls.append(.frontmostApplication)
            return state.frontmost
        }
    }

    func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot? {
        try state.withLock { state throws(WindowQueryError) -> WindowSnapshot? in
            state.calls.append(.focusedWindow)
            guard state.access.isGranted else { throw .accessibilityNotTrusted }
            guard let app = state.frontmost else { return nil }
            guard !state.refusingApps.contains(app.pid) else { throw .accessDenied(app) }
            guard
                let window = state.windows.first(where: { $0.id == state.focusedID && $0.app.pid == app.pid }),
                !state.onOtherSpace.contains(window.id)
            else {
                return nil
            }
            return Self.snapshot(of: window, in: state)
        }
    }

    func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot] {
        try state.withLock { state throws(WindowQueryError) -> [WindowSnapshot] in
            state.calls.append(.eligibleWindows(pids))
            guard state.access.isGranted else { throw .accessibilityNotTrusted }
            return state.windows
                .filter { window in
                    (pids?.contains(window.app.pid) ?? true) && !state.refusingApps.contains(window.app.pid)
                        && !state.onOtherSpace.contains(window.id)
                }
                .map { Self.snapshot(of: $0, in: state) }
        }
    }

    func runningApplications() async -> [RunningApplication] {
        state.withLock { $0.apps }
    }

    // MARK: WindowMoving

    func apply(_ plan: LayoutPlan) async -> ApplyReport {
        let isHolding = state.withLock { state in
            state.calls.append(.applyStarted(plan.windowIDs))
            return state.isHoldingMoves
        }
        applyStarts.yield(())
        if isHolding {
            await withCheckedContinuation { continuation in
                let stillHolding = state.withLock { state in
                    if state.isHoldingMoves { state.heldMoves.append(continuation) }
                    return state.isHoldingMoves
                }
                if !stillHolding { continuation.resume() }
            }
        }
        return state.withLock { state in
            defer { state.calls.append(.applyFinished) }
            var report = ApplyReport()
            for placement in plan.placements {
                report.outcomes[placement.windowID] = Self.move(placement, in: &state)
            }
            return report
        }
    }

    private static func move(_ placement: Placement, in state: inout State) -> ApplyReport.Outcome {
        guard
            let index = state.windows.firstIndex(where: { $0.id == placement.windowID }),
            !state.onOtherSpace.contains(placement.windowID)
        else {
            return .failed(.windowGone)
        }
        let app = state.windows[index].app
        guard state.access.isGranted, !state.refusingApps.contains(app.pid) else { return .failed(.notPermitted) }
        guard !state.unmovable.contains(placement.windowID) else { return .failed(.notMovable) }
        let actual = state.adjust(placement.frame)
        state.windows[index].frame = actual
        return .placed(actualFrame: actual)
    }

    // MARK: ScreenProviding

    func currentLayout() async -> ScreenLayout {
        state.withLock { state in
            state.calls.append(.currentLayout)
            return state.layout
        }
    }

    // MARK: Helpers

    private static func snapshot(of window: Window, in state: State) -> WindowSnapshot {
        WindowSnapshot(
            id: window.id, app: window.app, title: window.title, frame: window.frame,
            isFocused: window.id == state.focusedID && window.app.pid == state.frontmost?.pid)
    }
}
