import AppKit
import Foundation
import RutaCore
import Testing

@testable import RutaPlatform

private let rutaPID: ProcessID = 1
private let safari = WorkspaceApplication(pid: 200, bundleID: "com.apple.Safari", name: "Safari", isRegular: true)
private let agent = WorkspaceApplication(pid: 300, bundleID: "com.example.agent", name: "Agent", isRegular: false)
private let rutaAsRegularApp = WorkspaceApplication(
    pid: rutaPID, bundleID: "com.curtisolson.Ruta", name: "Ruta", isRegular: true)

@Suite("SystemNotification")
struct SystemNotificationTests {
    @Test(
        "Each notification has AppKit's name and is observed on the center that posts it",
        arguments: [
            (SystemNotification.application(.launched), NSWorkspace.didLaunchApplicationNotification, .workspace),
            (.application(.terminated), NSWorkspace.didTerminateApplicationNotification, .workspace),
            (.application(.activated), NSWorkspace.didActivateApplicationNotification, .workspace),
            (.application(.hidden), NSWorkspace.didHideApplicationNotification, .workspace),
            (.application(.unhidden), NSWorkspace.didUnhideApplicationNotification, .workspace),
            (.activeSpaceChanged, NSWorkspace.activeSpaceDidChangeNotification, .workspace),
            (.screenParametersChanged, NSApplication.didChangeScreenParametersNotification, .application),
        ] as [(SystemNotification, Notification.Name, SystemNotification.Center)]
    )
    func nameAndCenter(notification: SystemNotification, name: Notification.Name, center: SystemNotification.Center) {
        #expect(notification.name == name)
        #expect(notification.center == center)
    }

    @Test("allCases lists every notification once")
    func allCases() {
        let names = SystemNotification.allCases.map(\.name)
        #expect(names.count == 7)
        #expect(Set(names).count == names.count)
    }

    @Test(
        "Space and display changes become events whatever app is involved",
        arguments: [nil, safari, agent]
    )
    func appIndependentEvents(application: WorkspaceApplication?) {
        #expect(SystemNotification.activeSpaceChanged.event(for: application, ownPID: rutaPID) == .activeSpaceChanged)
        #expect(SystemNotification.screenParametersChanged.event(for: application, ownPID: rutaPID) == .displaysChanged)
    }

    @Test(
        "App notifications about a regular app become the matching events",
        arguments: [
            (
                SystemNotification.ApplicationNotification.launched,
                SystemEvent.applicationLaunched(safari.runningApplication)
            ),
            (.terminated, .applicationTerminated(safari.pid)),
            (.activated, .applicationActivated(safari.pid)),
            (.hidden, .applicationHidden(safari.pid)),
            (.unhidden, .applicationUnhidden(safari.pid)),
        ]
    )
    func appEvents(kind: SystemNotification.ApplicationNotification, expected: SystemEvent) {
        #expect(SystemNotification.application(kind).event(for: safari, ownPID: rutaPID) == expected)
    }

    @Test(
        "App notifications about agents, about Ruta, or without an app are ignored",
        arguments: SystemNotification.ApplicationNotification.allCases
    )
    func ignoredAppEvents(kind: SystemNotification.ApplicationNotification) {
        let notification = SystemNotification.application(kind)
        #expect(notification.event(for: agent, ownPID: rutaPID) == nil)
        #expect(notification.event(for: rutaAsRegularApp, ownPID: rutaPID) == nil)
        #expect(notification.event(for: nil, ownPID: rutaPID) == nil)
    }
}

@Suite("WorkspaceApplication")
struct WorkspaceApplicationTests {
    @Test("Only regular apps other than Ruta are eligible")
    func eligibility() {
        #expect(safari.isEligible(ownPID: rutaPID))
        #expect(!agent.isEligible(ownPID: rutaPID))
        #expect(!rutaAsRegularApp.isEligible(ownPID: rutaPID))
    }

    @Test("Converts to RutaCore's RunningApplication")
    func runningApplication() {
        #expect(safari.runningApplication == RunningApplication(pid: 200, bundleID: "com.apple.Safari", name: "Safari"))
    }

    @Test("Copies the facts out of NSRunningApplication")
    func fromRunningApplication() {
        // The test runner's own entry. Its values depend on how the tests are
        // launched (a command-line runner isn't registered with Launch Services
        // and reports pid -1), so compare against the source, not constants.
        let current = NSRunningApplication.current
        let copied = WorkspaceApplication(current)

        #expect(copied.pid == current.processIdentifier)
        #expect(copied.bundleID == current.bundleIdentifier)
        #expect(!copied.name.isEmpty)
        #expect(copied.isRegular == (current.activationPolicy == .regular))
    }
}
