import AppKit
import Foundation
import RutaCore
import Synchronization
import Testing

@testable import RutaPlatform

/// An ``AccessibilityAuthorizing`` without any access, so a
/// `SystemEventMonitor` under test never attaches real `AXObserver`s.
///
/// It counts subscriptions, to check that the monitor subscribes once per start.
private final class UntrustedAccessibility: AccessibilityAuthorizing {
    private let subscriptionCount = Mutex(0)

    /// How many times `accessChanges()` was called.
    var subscriptions: Int {
        subscriptionCount.withLock { $0 }
    }

    var access: AccessibilityAccess { .none }

    func accessChanges() -> AsyncStream<AccessibilityAccess> {
        subscriptionCount.withLock { $0 += 1 }
        let (stream, continuation) = AsyncStream.makeStream(of: AccessibilityAccess.self)
        continuation.yield(.none)
        return stream
    }

    func requestAccess() {}
}

/// A monitor wired to private notification centers, so tests post their own
/// notifications instead of depending on the real system. Its permission is
/// never trusted, so it never attaches real `AXObserver`s.
@MainActor
private struct Harness {
    let permissions = UntrustedAccessibility()
    let workspace = NotificationCenter()
    let application = NotificationCenter()
    let monitor: SystemEventMonitor

    init() {
        monitor = SystemEventMonitor(
            permissions: permissions,
            workspaceCenter: workspace,
            applicationCenter: application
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
