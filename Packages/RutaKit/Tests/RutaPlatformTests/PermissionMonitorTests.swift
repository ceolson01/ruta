import AppKit
import Foundation
import RutaCore
import Synchronization
import Testing

@testable import RutaPlatform

/// A stand-in for the system's Accessibility permission that tests can
/// change. It counts checks, prompts and confirming requests, so tests can
/// see what the monitor did.
private final class FakeAccess: Sendable {
    private struct State {
        var access: AccessibilityAccess
        /// What an app says when asked to confirm access to every app: as if
        /// the system's check lagged behind a grant when true.
        var appConfirms = false
        var checks = 0
        var prompts = 0
        var confirmations = 0
    }

    private let state: Mutex<State>

    init(_ access: AccessibilityAccess) {
        state = Mutex(State(access: access))
    }

    /// The access level as the fake system reports it.
    var access: AccessibilityAccess {
        get { state.withLock { $0.access } }
        set { state.withLock { $0.access = newValue } }
    }

    /// How many times the monitor read the access level.
    var checks: Int { state.withLock { $0.checks } }
    /// How many times the monitor showed the prompt.
    var prompts: Int { state.withLock { $0.prompts } }

    /// Whether an app confirms access to every app when asked.
    var appConfirms: Bool {
        get { state.withLock { $0.appConfirms } }
        set { state.withLock { $0.appConfirms = newValue } }
    }

    /// How many times the monitor asked an app to confirm.
    var confirmations: Int { state.withLock { $0.confirmations } }

    var api: AccessibilityTrustAPI {
        AccessibilityTrustAPI(
            access: { [self] in
                state.withLock { state in
                    state.checks += 1
                    return state.access
                }
            },
            prompt: { [self] in state.withLock { $0.prompts += 1 } },
            confirmsAccessToAllApps: { [self] in
                state.withLock { state in
                    state.confirmations += 1
                    return state.appConfirms
                }
            }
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
    let system: FakeAccess
    let distributed = NotificationCenter()
    let application = NotificationCenter()
    let workspace = NotificationCenter()
    let monitor: AccessibilityPermissionMonitor

    init(_ access: AccessibilityAccess = .none) {
        system = FakeAccess(access)
        monitor = AccessibilityPermissionMonitor(
            trustAPI: system.api,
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
    @Test("access reads the level fresh every time")
    func accessIsLive() {
        let harness = Harness(.none)
        #expect(harness.monitor.access == .none)
        harness.system.access = .someApps
        #expect(harness.monitor.access == .someApps)
    }

    @Test(
        "A stream starts with the current level, even before start()",
        arguments: [AccessibilityAccess.none, .someApps, .allApps]
    )
    func currentValueFirst(access: AccessibilityAccess) async {
        let harness = Harness(access)
        #expect(await firstElements(1, of: harness.monitor.accessChanges()) == [access])
    }

    @Test("requestAccess shows the prompt and changes nothing by itself")
    func requestAccess() {
        let harness = Harness(.none)
        harness.monitor.requestAccess()

        #expect(harness.system.prompts == 1)
        #expect(harness.monitor.access == .none)
    }

    @Test("Streams end when the monitor is deallocated")
    func streamsEndWithMonitor() async throws {
        var harness: Harness? = Harness(.none)
        let changes = try #require(harness?.monitor.accessChanges())
        harness?.monitor.start()

        harness = nil

        #expect(await allElements(of: changes) == [.none])
    }
}

@MainActor
@Suite("AccessibilityPermissionMonitor: changes")
struct PermissionMonitorChangeTests {
    @Test("Ruta becoming active reports a change once, and each later change")
    func rutaActivation() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()

        harness.system.access = .allApps
        harness.postRutaBecameActive()
        harness.postRutaBecameActive()  // Same level: not reported again.
        harness.system.access = .none
        harness.postRutaBecameActive()

        #expect(await firstElements(3, of: changes) == [.none, .allApps, .none])
    }

    @Test("Any app becoming active reports a change")
    func applicationActivation() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()

        harness.system.access = .allApps
        harness.postApplicationActivated()

        #expect(await firstElements(2, of: changes) == [.none, .allApps])
    }

    @Test("The Accessibility notification reports a change that is already visible")
    func accessibilityNotification() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()

        harness.system.access = .allApps
        harness.postAccessibilityListChanged()

        #expect(await firstElements(2, of: changes) == [.none, .allApps])
    }

    @Test("A change the notification came too early for is reported when the user switches apps")
    func laggingChange() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()

        // The notification arrives while the system still reports the old level...
        harness.postAccessibilityListChanged()
        // ...the new level shows up a moment later, and the user leaves System
        // Settings for another app.
        harness.system.access = .allApps
        harness.postApplicationActivated()

        #expect(await firstElements(2, of: changes) == [.none, .allApps])
    }

    @Test("Moving between some apps and all apps is reported like any other change")
    func partialAccess() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()

        harness.system.access = .someApps
        harness.postAccessibilityListChanged()
        // Short of every app, so an app is asked to confirm first.
        await harness.monitor.pendingSettingsCheck()
        harness.system.access = .allApps
        harness.postApplicationActivated()
        harness.system.access = .someApps
        harness.postRutaBecameActive()

        #expect(await firstElements(4, of: changes) == [.none, .someApps, .allApps, .someApps])
    }

    @Test("A listener that subscribed before start() catches up when it starts")
    func earlyListenerCatchesUp() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()

        harness.system.access = .allApps  // Changed while nothing was watching.
        harness.monitor.start()

        #expect(await firstElements(2, of: changes) == [.none, .allApps])
    }

    @Test("A stream never repeats the level it already has")
    func streamDeduplicates() async {
        let harness = Harness(.allApps)
        let changes = harness.monitor.accessChanges()
        // start() broadcasts `.allApps` to catch up early listeners; this
        // stream already has it and drops it.
        harness.monitor.start()

        harness.system.access = .none
        harness.postRutaBecameActive()

        #expect(await firstElements(2, of: changes) == [.allApps, .none])
    }
}

@MainActor
@Suite("AccessibilityPermissionMonitor: lifecycle")
struct PermissionMonitorLifecycleTests {
    @Test("Each hint checks the access level once, right as it's posted, and schedules nothing")
    func oneCheckPerHint() {
        // With access to every app, no app is asked to confirm, which would
        // read the level once more when it answers.
        let harness = Harness(.allApps)
        harness.monitor.start()
        let checksBefore = harness.system.checks

        harness.postEveryHint()

        #expect(harness.system.checks == checksBefore + 3)
    }

    @Test("After stop(), hints are ignored")
    func stopIgnoresHints() {
        let harness = Harness(.none)
        harness.monitor.start()
        harness.monitor.stop()
        let checksAfterStop = harness.system.checks

        harness.postEveryHint()

        #expect(harness.system.checks == checksAfterStop)
    }

    @Test("Starting twice observes each hint once, and stopping once leaves nothing observed")
    func startIsIdempotent() {
        let harness = Harness(.allApps)
        harness.monitor.start()
        harness.monitor.start()
        let checksAfterStart = harness.system.checks

        harness.postEveryHint()
        #expect(harness.system.checks == checksAfterStart + 3)

        harness.monitor.stop()
        let checksAfterStop = harness.system.checks
        harness.postEveryHint()
        #expect(harness.system.checks == checksAfterStop)
    }

    @Test("Restarting reports a change that happened while stopped")
    func restart() async {
        let harness = Harness(.none)
        let changes = harness.monitor.accessChanges()
        harness.monitor.start()
        harness.monitor.stop()
        harness.monitor.stop()

        harness.system.access = .allApps
        harness.postRutaBecameActive()  // Not observed while stopped.
        harness.monitor.start()

        #expect(await firstElements(2, of: changes) == [.none, .allApps])
    }
}

/// A settings change that leaves Ruta's level as it was: the user allowed a
/// different app, such as Ruta instead of Ruta Dev. And the system's check
/// lagging behind a grant, which an app's answer corrects.
@MainActor
@Suite("AccessibilityPermissionMonitor: changes that miss Ruta")
struct PermissionMonitorMissedChangeTests {
    @Test(
        "A settings change that leaves the level as it was is reported as missed, not as a change",
        arguments: [AccessibilityAccess.none, .someApps, .allApps]
    )
    func missed(access: AccessibilityAccess) async throws {
        var harness: Harness? = Harness(access)
        let changes = try #require(harness?.monitor.accessChanges())
        let missed = try #require(harness?.monitor.settingsChangesThatMissedRuta())
        harness?.monitor.start()

        harness?.postAccessibilityListChanged()
        await harness?.monitor.pendingSettingsCheck()
        harness = nil  // Ends the streams, so the test sees everything they got.

        #expect(await allElements(of: missed) == [access])
        #expect(await allElements(of: changes) == [access])
    }

    @Test("A settings change that changes the level is a change, not a miss")
    func reachedRuta() async {
        let harness = Harness(.none)
        let missed = harness.monitor.settingsChangesThatMissedRuta()
        harness.monitor.start()

        harness.system.access = .allApps
        harness.postAccessibilityListChanged()  // Reached Ruta.
        harness.postAccessibilityListChanged()  // Missed it: the level stayed.

        // Only the second notification is a miss, reporting the level it left.
        #expect(await firstElements(1, of: missed) == [.allApps])
    }

    @Test("When the system's check lags behind a grant, an app's answer reports it, and it isn't a miss")
    func appConfirmsGrant() async throws {
        var harness: Harness? = Harness(.none)
        let changes = try #require(harness?.monitor.accessChanges())
        let missed = try #require(harness?.monitor.settingsChangesThatMissedRuta())
        harness?.monitor.start()

        // The grant landed, but the system's check still says none.
        harness?.system.appConfirms = true
        harness?.postAccessibilityListChanged()
        await harness?.monitor.pendingSettingsCheck()
        #expect(harness?.system.confirmations == 1)
        harness = nil

        #expect(await allElements(of: changes) == [.none, .allApps])
        #expect(await allElements(of: missed) == [])
    }

    @Test("No app is asked after other hints, or when the check already says every app")
    func confirmationOnlyWhenNeeded() {
        let harness = Harness(.none)
        harness.monitor.start()

        harness.postRutaBecameActive()
        harness.postApplicationActivated()
        harness.system.access = .allApps
        harness.postAccessibilityListChanged()

        #expect(harness.system.confirmations == 0)
    }

    @Test("An answer that arrives after a newer check neither undoes it nor counts as a miss")
    func lateAnswer() async throws {
        var harness: Harness? = Harness(.someApps)
        let changes = try #require(harness?.monitor.accessChanges())
        let missed = try #require(harness?.monitor.settingsChangesThatMissedRuta())
        harness?.monitor.start()

        // The settings change waits on an app's answer...
        harness?.postAccessibilityListChanged()
        // ...while the user switches to Ruta, whose check sees every app.
        harness?.system.access = .allApps
        harness?.postRutaBecameActive()
        // The app then says no (it can lag too). The level must stay.
        await harness?.monitor.pendingSettingsCheck()
        harness = nil

        #expect(await allElements(of: changes) == [.someApps, .allApps])
        #expect(await allElements(of: missed) == [])
    }

    @Test("A newer settings change replaces one still waiting on an app")
    func newerChangeReplacesPending() async throws {
        var harness: Harness? = Harness(.none)
        let missed = try #require(harness?.monitor.settingsChangesThatMissedRuta())
        harness?.monitor.start()

        harness?.postAccessibilityListChanged()
        harness?.postAccessibilityListChanged()
        await harness?.monitor.pendingSettingsCheck()
        harness = nil

        // Two notifications, one decision: only the newer check reports.
        #expect(await allElements(of: missed) == [.none])
    }

    @Test("After stop(), settings changes aren't reported")
    func stoppedMonitorReportsNothing() async throws {
        var harness: Harness? = Harness(.none)
        let missed = try #require(harness?.monitor.settingsChangesThatMissedRuta())
        harness?.monitor.start()
        harness?.monitor.stop()

        harness?.postAccessibilityListChanged()
        harness = nil  // Ends the stream, so the test can see everything it got.

        #expect(await allElements(of: missed) == [])
    }
}
