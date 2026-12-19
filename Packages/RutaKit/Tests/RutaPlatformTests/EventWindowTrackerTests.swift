import RutaCore
import Testing

@testable import RutaPlatform

/// Window elements are plain strings here: the tracker only needs them to be
/// `Hashable`.
private typealias Tracker = WindowTracker<String>

private let pid: ProcessID = 42
private let firstID = WindowID(rawValue: 101)
private let secondID = WindowID(rawValue: 102)

/// A `resolveID` closure that fails the test if the tracker calls it.
private func mustNotResolve() -> WindowID? {
    Issue.record("The tracker asked Accessibility for an ID it should have known, or couldn't ask for")
    return nil
}

@Suite("WindowTracker: bookkeeping")
struct WindowTrackerBookkeepingTests {
    @Test("Tracking a window twice keeps its first ID")
    func trackIsIdempotent() {
        var tracker = Tracker(pid: pid)
        let first = tracker.track("a", as: firstID)
        let second = tracker.track("a", as: secondID)

        #expect(first)
        #expect(!second)
        #expect(tracker.windowID(of: "a") == firstID)
    }

    @Test("Untracking returns the window's ID once")
    func untrack() {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        let first = tracker.untrack("a")
        let second = tracker.untrack("a")

        #expect(first == firstID)
        #expect(second == nil)
        #expect(tracker.windowID(of: "a") == nil)
    }

    @Test("Untracking everything returns every window with its ID and leaves the registry empty")
    func untrackAll() {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        tracker.track("b", as: secondID)
        let untracked = tracker.untrackAll()
        let untrackedAgain = tracker.untrackAll()

        // The IDs are what the observer reports as destroyed when the app
        // quits; the elements are what it unregisters when observing stops.
        #expect(untracked == ["a": firstID, "b": secondID])
        #expect(tracker.trackedWindows.isEmpty)
        #expect(untrackedAgain.isEmpty)
    }

    @Test("Windows the app already reported closed aren't returned again when it quits")
    func untrackAllAfterDestroy() {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        tracker.track("b", as: secondID)
        _ = tracker.handle(.elementDestroyed, from: "a", resolveID: mustNotResolve)

        // So .windowDestroyed is published once per window, not twice.
        #expect(tracker.untrackAll() == ["b": secondID])
    }

    @Test("A window's whole life: attach, open another, close one, detach")
    func lifecycle() {
        var tracker = Tracker(pid: pid)
        // Attaching finds one existing window.
        tracker.track("existing", as: firstID)

        let created = tracker.handle(.windowCreated, from: "new") { secondID }
        #expect(created == .init(event: .windowCreated(secondID, pid), newWindow: "new"))

        let closed = tracker.handle(.elementDestroyed, from: "existing", resolveID: mustNotResolve)
        #expect(closed == .init(event: .windowDestroyed(firstID)))

        let remaining = tracker.untrackAll()
        #expect(remaining == ["new": secondID])
    }
}

@Suite("WindowTracker: notifications")
struct WindowTrackerNotificationTests {
    @Test("A new window is tracked, reported, and handed back for observing")
    func windowCreated() {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(.windowCreated, from: "a") { firstID }

        #expect(outcome == .init(event: .windowCreated(firstID, pid), newWindow: "a"))
        #expect(tracker.windowID(of: "a") == firstID)
    }

    @Test("A window announced twice is reported once")
    func windowCreatedTwice() {
        var tracker = Tracker(pid: pid)
        _ = tracker.handle(.windowCreated, from: "a") { firstID }
        let second = tracker.handle(.windowCreated, from: "a", resolveID: mustNotResolve)

        #expect(second == .ignored)
    }

    @Test("A created element without a window ID is ignored and not tracked")
    func windowCreatedWithoutID() {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(.windowCreated, from: "a") { nil }

        #expect(outcome == .ignored)
        #expect(tracker.trackedWindows.isEmpty)
    }

    @Test("Focus moving to a tracked window reports it without asking Accessibility")
    func focusKnownWindow() {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        let outcome = tracker.handle(.focusedWindowChanged, from: "a", resolveID: mustNotResolve)

        #expect(outcome == .init(event: .focusedWindowChanged(firstID, pid)))
    }

    @Test("Focus moving to a window the registry missed adopts it")
    func focusUnknownWindow() {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(.focusedWindowChanged, from: "a") { firstID }

        #expect(outcome == .init(event: .focusedWindowChanged(firstID, pid), newWindow: "a"))
        #expect(tracker.windowID(of: "a") == firstID)
    }

    @Test("Focus moving to something that isn't a window reports no focused window")
    func focusNothing() {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(.focusedWindowChanged, from: "app") { nil }

        #expect(outcome == .init(event: .focusedWindowChanged(nil, pid)))
        #expect(tracker.trackedWindows.isEmpty)
    }

    @Test("A destroyed window is reported by its remembered ID and forgotten")
    func destroyed() {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        let outcome = tracker.handle(.elementDestroyed, from: "a", resolveID: mustNotResolve)

        #expect(outcome == .init(event: .windowDestroyed(firstID)))
        #expect(tracker.windowID(of: "a") == nil)
    }

    @Test("A destroyed element the tracker never knew is ignored, and never asked for its ID")
    func destroyedUnknown() {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(.elementDestroyed, from: "a", resolveID: mustNotResolve)

        #expect(outcome == .ignored)
    }

    @Test(
        "Changes to a tracked window become the matching events",
        arguments: [
            (AXNotification.windowMoved, SystemEvent.windowMoved(firstID)),
            (.windowResized, .windowResized(firstID)),
            (.windowMiniaturized, .windowMinimized(firstID)),
            (.windowDeminiaturized, .windowDeminimized(firstID)),
        ]
    )
    func changes(notification: AXNotification, expected: SystemEvent) {
        var tracker = Tracker(pid: pid)
        tracker.track("a", as: firstID)
        let outcome = tracker.handle(notification, from: "a", resolveID: mustNotResolve)

        #expect(outcome == .init(event: expected))
    }

    @Test(
        "A change to a window the registry misses is still reported, without adopting it",
        arguments: [AXNotification.windowMoved, .windowResized, .windowMiniaturized, .windowDeminiaturized]
    )
    func changeToUnknownWindow(notification: AXNotification) {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(notification, from: "a") { firstID }

        #expect(outcome.event != nil)
        #expect(outcome.newWindow == nil)
        #expect(tracker.trackedWindows.isEmpty)
    }

    @Test(
        "A change to an element without a window ID is ignored",
        arguments: [AXNotification.windowMoved, .windowResized, .windowMiniaturized, .windowDeminiaturized]
    )
    func changeWithoutID(notification: AXNotification) {
        var tracker = Tracker(pid: pid)
        let outcome = tracker.handle(notification, from: "a") { nil }

        #expect(outcome == .ignored)
    }
}
