import AppKit
import Foundation
import RutaCore
import Synchronization
import Testing

@testable import RutaPlatform

/// An ``AccessibilityAuthorizing`` whose access level the test controls.
///
/// It counts subscriptions, to check that the monitor subscribes once per start.
private final class FakeAccessibility: AccessibilityAuthorizing {
    private struct State {
        var access: AccessibilityAccess
        var subscribers: [AsyncStream<AccessibilityAccess>.Continuation] = []
    }

    private let state: Mutex<State>

    init(_ access: AccessibilityAccess) {
        state = Mutex(State(access: access))
    }

    /// How many times `accessChanges()` was called.
    var subscriptions: Int {
        state.withLock { $0.subscribers.count }
    }

    var access: AccessibilityAccess {
        state.withLock { $0.access }
    }

    func accessChanges() -> AsyncStream<AccessibilityAccess> {
        let (stream, continuation) = AsyncStream.makeStream(of: AccessibilityAccess.self)
        state.withLock { state in
            continuation.yield(state.access)
            state.subscribers.append(continuation)
        }
        return stream
    }

    /// The event monitor doesn't listen for these, so there are none.
    func settingsChangesThatMissedRuta() -> AsyncStream<AccessibilityAccess> {
        AsyncStream { $0.finish() }
    }

    func requestAccess() {}

    /// Changes the access level, as the user would in System Settings, and
    /// tells every subscriber.
    func change(to access: AccessibilityAccess) {
        state.withLock { state in
            state.access = access
            for subscriber in state.subscribers {
                subscriber.yield(access)
            }
        }
    }
}

/// Stands in for ``ApplicationObserverPool`` and records each action the
/// monitor hands it, instead of attaching real `AXObserver`s.
@AXActor
private final class RecordingObservers: ObserverAttaching {
    /// Every action, in the order the monitor handed them over.
    nonisolated let actions: AsyncStream<ObserverAttachmentPolicy.Action>
    private nonisolated let continuation: AsyncStream<ObserverAttachmentPolicy.Action>.Continuation

    nonisolated init() {
        (actions, continuation) = AsyncStream.makeStream(of: ObserverAttachmentPolicy.Action.self)
    }

    func apply(_ action: ObserverAttachmentPolicy.Action) {
        continuation.yield(action)
    }
}

private let rutaPID = ProcessInfo.processInfo.processIdentifier
private let safari = WorkspaceApplication.fixture(pid: rutaPID + 1, name: "Safari")
private let agent = WorkspaceApplication.fixture(pid: rutaPID + 2, name: "Agent", isRegular: false)

/// A monitor wired to private notification centers, a made-up list of running
/// apps, and a recorder in place of the real observers, so tests post their
/// own notifications and never touch Accessibility.
@MainActor
private struct Harness {
    let permissions: FakeAccessibility
    let observers = RecordingObservers()
    let workspace = NotificationCenter()
    let application = NotificationCenter()
    let monitor: SystemEventMonitor

    init(_ access: AccessibilityAccess = .none, running: [WorkspaceApplication] = [safari, agent]) {
        permissions = FakeAccessibility(access)
        monitor = SystemEventMonitor(
            permissions: permissions,
            workspaceCenter: workspace,
            applicationCenter: application,
            runningApplications: { running },
            makeObservers: { [observers] _ in observers }
        )
    }

    func post(_ notification: SystemNotification, userInfo: [AnyHashable: Any]? = nil) {
        let center = notification.center == .workspace ? workspace : application
        center.post(name: notification.name, object: nil, userInfo: userInfo)
    }
}

@MainActor
@Suite("SystemEventMonitor")
struct SystemEventMonitorTests {
    @Test("Display changes become .displaysChanged")
    func displays() async {
        let harness = Harness()
        let events = harness.monitor.events()
        harness.monitor.start()

        harness.post(.screenParametersChanged)

        #expect(await firstElements(1, of: events) == [.displaysChanged])
    }

    @Test("Space switches become .activeSpaceChanged")
    func spaces() async {
        let harness = Harness()
        let events = harness.monitor.events()
        harness.monitor.start()

        harness.post(.activeSpaceChanged)

        #expect(await firstElements(1, of: events) == [.activeSpaceChanged])
    }

    @Test("App notifications about apps Ruta doesn't track produce no events")
    func ineligibleApps() async {
        let harness = Harness()
        let events = harness.monitor.events()
        harness.monitor.start()

        // The test runner's own process: not a regular app, so never reported.
        let ownProcess = [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current]
        harness.post(.application(.launched), userInfo: ownProcess)
        harness.post(.application(.activated), userInfo: ownProcess)
        harness.post(.application(.terminated))  // No app at all.
        harness.post(.activeSpaceChanged)

        #expect(await firstElements(1, of: events) == [.activeSpaceChanged])
    }

    @Test("Every listener gets every event")
    func fanOut() async {
        let harness = Harness()
        let first = harness.monitor.events()
        let second = harness.monitor.events()
        harness.monitor.start()

        harness.post(.screenParametersChanged)
        harness.post(.activeSpaceChanged)

        #expect(await firstElements(2, of: first) == [.displaysChanged, .activeSpaceChanged])
        #expect(await firstElements(2, of: second) == [.displaysChanged, .activeSpaceChanged])
    }

    @Test("Starting twice observes and subscribes once")
    func startIsIdempotent() async {
        let harness = Harness()
        let events = harness.monitor.events()
        harness.monitor.start()
        harness.monitor.start()

        harness.post(.screenParametersChanged)
        harness.post(.activeSpaceChanged)

        // A second registration would deliver .displaysChanged twice.
        #expect(await firstElements(2, of: events) == [.displaysChanged, .activeSpaceChanged])
        #expect(harness.permissions.subscriptions == 1)
    }

    @Test("Stopping ends delivery until the monitor starts again; stopping twice is harmless")
    func stopAndRestart() async {
        let harness = Harness()
        let events = harness.monitor.events()
        harness.monitor.start()
        harness.monitor.stop()
        harness.monitor.stop()

        harness.post(.screenParametersChanged)  // Not observed while stopped.
        harness.monitor.start()
        harness.post(.activeSpaceChanged)

        #expect(await firstElements(1, of: events) == [.activeSpaceChanged])
        #expect(harness.permissions.subscriptions == 2)
    }

    @Test("Streams end when the monitor is deallocated")
    func streamsEndWithMonitor() async throws {
        var harness: Harness? = Harness()
        let events = try #require(harness?.monitor.events())
        harness?.monitor.start()

        harness = nil

        #expect(await allElements(of: events) == [])
    }
}

@MainActor
@Suite("SystemEventMonitor: observers")
struct SystemEventMonitorObserverTests {
    @Test(
        "With access at start, every eligible running app is attached",
        arguments: [AccessibilityAccess.someApps, .allApps]
    )
    func accessAtStart(access: AccessibilityAccess) async {
        let harness = Harness(access, running: [safari, agent])
        harness.monitor.start()

        #expect(await firstElements(1, of: harness.observers.actions) == [.attach([safari.runningApplication])])
    }

    @Test("Access granted while running attaches, and revoking it detaches everything")
    func accessChangesWhileRunning() async {
        let harness = Harness(.none, running: [safari, agent])
        harness.monitor.start()

        harness.permissions.change(to: .someApps)
        harness.permissions.change(to: .none)

        #expect(
            await firstElements(2, of: harness.observers.actions) == [
                .attach([safari.runningApplication]), .detachAll,
            ])
    }

    @Test("Stopping detaches every observer")
    func stopDetaches() async {
        let harness = Harness(.none)
        harness.monitor.start()
        harness.monitor.stop()

        #expect(await firstElements(1, of: harness.observers.actions) == [.detachAll])
    }
}
