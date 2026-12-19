import AppKit
import Foundation
import Synchronization
import Testing

@testable import RutaPlatform

/// A stand-in for the system's Accessibility permission that tests can flip.
/// It counts checks and prompts, so tests can see what the monitor did.
private final class FakeTrust: Sendable {
    private struct State {
        var isTrusted: Bool
        var checks = 0
        var prompts = 0
    }

    private let state: Mutex<State>

    init(trusted: Bool) {
        state = Mutex(State(isTrusted: trusted))
    }

    /// The permission as the fake system reports it.
    var isTrusted: Bool {
        get { state.withLock { $0.isTrusted } }
        set { state.withLock { $0.isTrusted = newValue } }
    }

    /// How many times the monitor read the permission.
    var checks: Int { state.withLock { $0.checks } }
    /// How many times the monitor showed the prompt.
    var prompts: Int { state.withLock { $0.prompts } }

    var api: AccessibilityTrustAPI {
        AccessibilityTrustAPI(
            isTrusted: { [self] in
                state.withLock { state in
                    state.checks += 1
                    return state.isTrusted
                }
            },
            prompt: { [self] in state.withLock { $0.prompts += 1 } }
        )
    }
}

/// A monitor wired to a fake permission and private notification centers.
///
/// The tests run on the main actor, and a center delivers to a main-queue
/// observer before `post` returns when it's posted from the main thread. So
/// each `post…` below has done all its work by the time it returns, and a
/// test can check what didn't happen without waiting.
@MainActor
private struct Harness {
    let trust: FakeTrust
    let distributed = NotificationCenter()
    let application = NotificationCenter()
    let workspace = NotificationCenter()
    let monitor: AccessibilityPermissionMonitor

    init(trusted: Bool = false) {
        trust = FakeTrust(trusted: trusted)
        monitor = AccessibilityPermissionMonitor(
            trustAPI: trust.api,
            distributedCenter: distributed,
            applicationCenter: application,
            workspaceCenter: workspace
        )
    }

    /// What System Settings posts when the Accessibility list changes.
    func postAccessibilityListChanged() {
        distributed.post(name: AccessibilityPermissionMonitor.accessibilityListChanged, object: nil)
    }

    func postRutaBecameActive() {
        application.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    /// What `NSWorkspace` posts when any app, such as the one the user
    /// switches to after leaving System Settings, becomes active.
    func postApplicationActivated() {
        workspace.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    /// Every hint the monitor listens for, once each.
    func postEveryHint() {
        postAccessibilityListChanged()
        postRutaBecameActive()
        postApplicationActivated()
    }
}

@MainActor
@Suite("AccessibilityPermissionMonitor: reading")
struct PermissionMonitorReadingTests {
    @Test("isTrusted reads the permission fresh every time")
    func isTrustedIsLive() {
        let harness = Harness(trusted: false)
        #expect(!harness.monitor.isTrusted)
        harness.trust.isTrusted = true
        #expect(harness.monitor.isTrusted)
    }

    @Test("A stream starts with the current value, even before start()", arguments: [false, true])
    func currentValueFirst(trusted: Bool) async {
        let harness = Harness(trusted: trusted)
        #expect(await firstElements(1, of: harness.monitor.trustChanges()) == [trusted])
    }

    @Test("requestTrust shows the prompt and changes nothing by itself")
    func requestTrust() {
        let harness = Harness(trusted: false)
        harness.monitor.requestTrust()

        #expect(harness.trust.prompts == 1)
        #expect(!harness.monitor.isTrusted)
    }

    @Test("Streams end when the monitor is deallocated")
    func streamsEndWithMonitor() async throws {
        var harness: Harness? = Harness(trusted: false)
        let changes = try #require(harness?.monitor.trustChanges())
        harness?.monitor.start()

        harness = nil

        #expect(await allElements(of: changes) == [false])
    }
}

@MainActor
@Suite("AccessibilityPermissionMonitor: changes")
struct PermissionMonitorChangeTests {
    @Test("Ruta becoming active reports a change once, and each later change")
    func rutaActivation() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()
        harness.monitor.start()

        harness.trust.isTrusted = true
        harness.postRutaBecameActive()
        harness.postRutaBecameActive()  // Same value: not reported again.
        harness.trust.isTrusted = false
        harness.postRutaBecameActive()

        #expect(await firstElements(3, of: changes) == [false, true, false])
    }

    @Test("Any app becoming active reports a change")
    func applicationActivation() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()
        harness.monitor.start()

        harness.trust.isTrusted = true
        harness.postApplicationActivated()

        #expect(await firstElements(2, of: changes) == [false, true])
    }

    @Test("The Accessibility notification reports a change that is already visible")
    func accessibilityNotification() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()
        harness.monitor.start()

        harness.trust.isTrusted = true
        harness.postAccessibilityListChanged()

        #expect(await firstElements(2, of: changes) == [false, true])
    }

    @Test("A change the notification came too early for is reported when the user switches apps")
    func laggingChange() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()
        harness.monitor.start()

        // The notification arrives while the system still reports the old value...
        harness.postAccessibilityListChanged()
        // ...the new value shows up a moment later, and the user leaves System
        // Settings for another app.
        harness.trust.isTrusted = true
        harness.postApplicationActivated()

        #expect(await firstElements(2, of: changes) == [false, true])
    }

    @Test("A listener that subscribed before start() catches up when it starts")
    func earlyListenerCatchesUp() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()

        harness.trust.isTrusted = true  // Changed while nothing was watching.
        harness.monitor.start()

        #expect(await firstElements(2, of: changes) == [false, true])
    }

    @Test("A stream never repeats the value it already has")
    func streamDeduplicates() async {
        let harness = Harness(trusted: true)
        let changes = harness.monitor.trustChanges()
        // start() broadcasts `true` to catch up early listeners; this stream
        // already has it and drops it.
        harness.monitor.start()

        harness.trust.isTrusted = false
        harness.postRutaBecameActive()

        #expect(await firstElements(2, of: changes) == [true, false])
    }
}

@MainActor
@Suite("AccessibilityPermissionMonitor: lifecycle")
struct PermissionMonitorLifecycleTests {
    @Test("Each hint checks the permission once, right as it's posted, and schedules nothing")
    func oneCheckPerHint() {
        let harness = Harness(trusted: false)
        harness.monitor.start()
        let checksBefore = harness.trust.checks

        harness.postEveryHint()

        #expect(harness.trust.checks == checksBefore + 3)
    }

    @Test("After stop(), hints are ignored")
    func stopIgnoresHints() {
        let harness = Harness(trusted: false)
        harness.monitor.start()
        harness.monitor.stop()
        let checksAfterStop = harness.trust.checks

        harness.postEveryHint()

        #expect(harness.trust.checks == checksAfterStop)
    }

    @Test("Starting twice observes each hint once, and stopping once leaves nothing observed")
    func startIsIdempotent() {
        let harness = Harness(trusted: false)
        harness.monitor.start()
        harness.monitor.start()
        let checksAfterStart = harness.trust.checks

        harness.postEveryHint()
        #expect(harness.trust.checks == checksAfterStart + 3)

        harness.monitor.stop()
        let checksAfterStop = harness.trust.checks
        harness.postEveryHint()
        #expect(harness.trust.checks == checksAfterStop)
    }

    @Test("Restarting reports a change that happened while stopped")
    func restart() async {
        let harness = Harness(trusted: false)
        let changes = harness.monitor.trustChanges()
        harness.monitor.start()
        harness.monitor.stop()
        harness.monitor.stop()

        harness.trust.isTrusted = true
        harness.postRutaBecameActive()  // Not observed while stopped.
        harness.monitor.start()

        #expect(await firstElements(2, of: changes) == [false, true])
    }
}
