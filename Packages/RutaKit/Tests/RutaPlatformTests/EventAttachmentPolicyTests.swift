import RutaCore
import Testing

@testable import RutaPlatform

private let rutaPID: ProcessID = 1
private let safari = WorkspaceApplication.fixture(pid: 200, name: "Safari")
private let terminal = WorkspaceApplication.fixture(pid: 201, name: "Terminal")
private let agent = WorkspaceApplication.fixture(pid: 300, name: "Agent", isRegular: false)
private let ruta = WorkspaceApplication.fixture(pid: rutaPID, name: "Ruta")

/// A policy that has already been told Ruta has `access`.
private func policy(with access: AccessibilityAccess) -> ObserverAttachmentPolicy {
    var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
    _ = policy.accessChanged(to: access, runningApplications: [])
    return policy
}

/// Stands in for listing the running apps, and fails the test if it's called.
private func mustNotListApplications() -> [WorkspaceApplication] {
    Issue.record("Listed the running apps although access wasn't granted")
    return []
}

@Suite("ObserverAttachmentPolicy: access")
struct ObserverAttachmentPolicyAccessTests {
    @Test(
        "Granting access, for some apps or all, attaches every eligible running app, and only those",
        arguments: [AccessibilityAccess.someApps, .allApps]
    )
    func granted(access: AccessibilityAccess) {
        var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        let action = policy.accessChanged(to: access, runningApplications: [safari, agent, ruta, terminal])

        #expect(action == .attach([safari.runningApplication, terminal.runningApplication]))
        #expect(policy.access == access)
    }

    @Test("Granting access with no eligible apps running does nothing")
    func grantedWithNothingToObserve() {
        var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        let action = policy.accessChanged(to: .allApps, runningApplications: [agent, ruta])

        #expect(action == nil)
        #expect(policy.access == .allApps)
    }

    @Test(
        "Moving between some apps and all apps attaches every eligible app again",
        arguments: [
            (AccessibilityAccess.someApps, AccessibilityAccess.allApps),
            (.allApps, .someApps),
        ]
    )
    func grantedLevelChanges(from previous: AccessibilityAccess, to next: AccessibilityAccess) {
        // Apps already observed are skipped by the pool, so this reaches the
        // apps that only just allowed Ruta.
        var policy = policy(with: previous)
        let action = policy.accessChanged(to: next, runningApplications: [safari, agent])

        #expect(action == .attach([safari.runningApplication]))
        #expect(policy.access == next)
    }

    @Test(
        "Repeating the current access level changes nothing and doesn't list apps",
        arguments: [AccessibilityAccess.none, .someApps, .allApps]
    )
    func unchanged(access: AccessibilityAccess) {
        var policy = policy(with: access)
        let action = policy.accessChanged(to: access, runningApplications: mustNotListApplications())

        #expect(action == nil)
    }

    @Test("Revoking access entirely detaches everything, once", arguments: [AccessibilityAccess.someApps, .allApps])
    func revoked(from access: AccessibilityAccess) {
        var policy = policy(with: access)
        let revoked = policy.accessChanged(to: .none, runningApplications: mustNotListApplications())
        let revokedAgain = policy.accessChanged(to: .none, runningApplications: mustNotListApplications())

        #expect(revoked == .detachAll)
        #expect(revokedAgain == nil)
        #expect(policy.access == .none)
    }
}

@Suite("ObserverAttachmentPolicy: notifications")
struct ObserverAttachmentPolicyNotificationTests {
    @Test("Without access, no notification attaches or detaches anything", arguments: SystemNotification.allCases)
    func noAccess(notification: SystemNotification) {
        let policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        #expect(policy.action(for: notification, application: safari) == nil)
    }

    @Test(
        "An eligible app is attached when it launches or activates, with access for some apps or all",
        arguments: [SystemNotification.ApplicationNotification.launched, .activated],
        [AccessibilityAccess.someApps, .allApps]
    )
    func attachOnLaunchOrActivation(kind: SystemNotification.ApplicationNotification, access: AccessibilityAccess) {
        let policy = policy(with: access)
        #expect(policy.action(for: .application(kind), application: safari) == .attach([safari.runningApplication]))
    }

    @Test(
        "Agents and Ruta itself are never attached",
        arguments: [SystemNotification.ApplicationNotification.launched, .activated]
    )
    func neverAttachIneligible(kind: SystemNotification.ApplicationNotification) {
        let policy = policy(with: .allApps)
        #expect(policy.action(for: .application(kind), application: agent) == nil)
        #expect(policy.action(for: .application(kind), application: ruta) == nil)
    }

    @Test("Any app that terminates is detached, even one that isn't regular any more")
    func detachOnTerminate() {
        let policy = policy(with: .allApps)
        #expect(policy.action(for: .application(.terminated), application: safari) == .detach(safari.pid))
        #expect(policy.action(for: .application(.terminated), application: agent) == .detach(agent.pid))
    }

    @Test(
        "Hiding, Spaces, displays, and notifications without an app change nothing",
        arguments: [
            (SystemNotification.application(.hidden), safari),
            (.application(.unhidden), safari),
            (.activeSpaceChanged, nil),
            (.screenParametersChanged, nil),
            (.application(.launched), nil),
            (.application(.terminated), nil),
        ] as [(SystemNotification, WorkspaceApplication?)]
    )
    func noAction(notification: SystemNotification, application: WorkspaceApplication?) {
        let policy = policy(with: .allApps)
        #expect(policy.action(for: notification, application: application) == nil)
    }
}
