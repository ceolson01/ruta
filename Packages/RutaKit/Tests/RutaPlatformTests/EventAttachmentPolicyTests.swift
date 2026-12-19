import RutaCore
import Testing

@testable import RutaPlatform

private let rutaPID: ProcessID = 1
private let safari = WorkspaceApplication(pid: 200, bundleID: "com.apple.Safari", name: "Safari", isRegular: true)
private let terminal = WorkspaceApplication(pid: 201, bundleID: "com.apple.Terminal", name: "Terminal", isRegular: true)
private let agent = WorkspaceApplication(pid: 300, bundleID: "com.example.agent", name: "Agent", isRegular: false)
private let ruta = WorkspaceApplication(pid: rutaPID, bundleID: "com.curtisolson.Ruta", name: "Ruta", isRegular: true)

/// A policy that has already been told Accessibility is trusted.
private func trustedPolicy() -> ObserverAttachmentPolicy {
    var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
    _ = policy.trustChanged(to: true, runningApplications: [])
    return policy
}

/// Stands in for listing the running apps, and fails the test if it's called.
private func mustNotListApplications() -> [WorkspaceApplication] {
    Issue.record("Listed the running apps although trust wasn't just granted")
    return []
}

@Suite("ObserverAttachmentPolicy: trust")
struct ObserverAttachmentPolicyTrustTests {
    @Test("Granting trust attaches every eligible running app, and only those")
    func granted() {
        var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        let action = policy.trustChanged(to: true, runningApplications: [safari, agent, ruta, terminal])

        #expect(action == .attach([safari.runningApplication, terminal.runningApplication]))
        #expect(policy.isTrusted)
    }

    @Test("Granting trust with no eligible apps running does nothing")
    func grantedWithNothingToObserve() {
        var policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        let action = policy.trustChanged(to: true, runningApplications: [agent, ruta])

        #expect(action == nil)
        #expect(policy.isTrusted)
    }

    @Test("Repeating the current trust value changes nothing and doesn't list apps")
    func unchanged() {
        var untrusted = ObserverAttachmentPolicy(ownPID: rutaPID)
        let stillUntrusted = untrusted.trustChanged(to: false, runningApplications: mustNotListApplications())

        var trusted = trustedPolicy()
        let stillTrusted = trusted.trustChanged(to: true, runningApplications: mustNotListApplications())

        #expect(stillUntrusted == nil)
        #expect(stillTrusted == nil)
    }

    @Test("Revoking trust detaches everything, once")
    func revoked() {
        var policy = trustedPolicy()
        let revoked = policy.trustChanged(to: false, runningApplications: mustNotListApplications())
        let revokedAgain = policy.trustChanged(to: false, runningApplications: mustNotListApplications())

        #expect(revoked == .detachAll)
        #expect(revokedAgain == nil)
        #expect(!policy.isTrusted)
    }
}

@Suite("ObserverAttachmentPolicy: notifications")
struct ObserverAttachmentPolicyNotificationTests {
    @Test("Without trust, no notification attaches or detaches anything", arguments: SystemNotification.allCases)
    func untrusted(notification: SystemNotification) {
        let policy = ObserverAttachmentPolicy(ownPID: rutaPID)
        #expect(policy.action(for: notification, application: safari) == nil)
    }

    @Test(
        "An eligible app is attached when it launches or activates",
        arguments: [SystemNotification.ApplicationNotification.launched, .activated]
    )
    func attachOnLaunchOrActivation(kind: SystemNotification.ApplicationNotification) {
        let policy = trustedPolicy()
        #expect(policy.action(for: .application(kind), application: safari) == .attach([safari.runningApplication]))
    }

    @Test(
        "Agents and Ruta itself are never attached",
        arguments: [SystemNotification.ApplicationNotification.launched, .activated]
    )
    func neverAttachIneligible(kind: SystemNotification.ApplicationNotification) {
        let policy = trustedPolicy()
        #expect(policy.action(for: .application(kind), application: agent) == nil)
        #expect(policy.action(for: .application(kind), application: ruta) == nil)
    }

    @Test("Any app that terminates is detached, even one that isn't regular any more")
    func detachOnTerminate() {
        let policy = trustedPolicy()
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
        let policy = trustedPolicy()
        #expect(policy.action(for: notification, application: application) == nil)
    }
}
