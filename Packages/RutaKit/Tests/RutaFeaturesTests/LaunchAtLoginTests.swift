import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Launch at login", .timeLimit(.minutes(1)))
struct LaunchAtLoginTests {
    // MARK: Starting out

    @Test(
        "Starts from the system's status",
        arguments: [
            (LoginItemStatus.enabled, true, LaunchAtLogin.State.on),
            (.notRegistered, false, .off),
            // Never registered: macOS can say "not found", which is off too.
            (.notFound, false, .off),
            // In the list but not allowed: the switch is on, and says so.
            (.requiresApproval, true, .needsApproval),
        ])
    func startsFromStatus(status: LoginItemStatus, isOn: Bool, state: LaunchAtLogin.State) {
        let setting = LaunchAtLogin(loginItem: FakeLoginItem(status: status))
        #expect(setting.status == status)
        #expect(setting.isOn == isOn)
        #expect(setting.state == state)
        #expect(!setting.isChanging)
    }

    // MARK: Turning it on and off

    @Test("Turning it on registers Ruta")
    func turnOn() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(loginItem.registerCount == 1)
        #expect(setting.isOn)
        #expect(setting.state == .on)
        #expect(setting.failure == nil)
    }

    @Test("Turning it off unregisters Ruta")
    func turnOff() async {
        let loginItem = FakeLoginItem(status: .enabled)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        #expect(loginItem.unregisterCount == 1)
        #expect(!setting.isOn)
        #expect(setting.state == .off)
    }

    @Test("Turning it on from \"not found\" registers Ruta")
    func turnOnFromNotFound() async {
        let loginItem = FakeLoginItem(status: .notFound)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(loginItem.registerCount == 1)
        #expect(setting.state == .on)
    }

    @Test("Asking for what the switch already shows does nothing")
    func noChange() async {
        let loginItem = FakeLoginItem(status: .enabled)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        #expect(!setting.isChanging)
        #expect(loginItem.registerCount == 0)
    }

    @Test("Turning it on when macOS wants approval first: needs approval, with the switch on")
    func turnOnNeedsApproval() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.registerLeaves(.requiresApproval)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.isOn)
        #expect(setting.state == .needsApproval)
        #expect(setting.failure == nil)
    }

    @Test("Turning it off while it awaits approval removes it")
    func turnOffWhileAwaitingApproval() async {
        let loginItem = FakeLoginItem(status: .requiresApproval)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        #expect(loginItem.unregisterCount == 1)
        #expect(setting.state == .off)
    }

    @Test("Opening Login Items asks the system to")
    func openSettings() {
        let loginItem = FakeLoginItem(status: .requiresApproval)
        LaunchAtLogin(loginItem: loginItem).openLoginItemsSettings()
        #expect(loginItem.settingsOpenCount == 1)
    }

    // MARK: While a change is in progress

    @Test("The switch shows a change right away, and ignores another until it's done")
    func inProgress() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.holdChanges()
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        #expect(setting.isChanging)
        #expect(setting.isOn)
        #expect(setting.state == .on)

        // Flipped back before the system has finished: ignored.
        setting.setOn(false)
        #expect(setting.isOn)
        // Ruta becomes active meanwhile: the change reads the status itself
        // when it's done, so a refresh leaves it alone.
        loginItem.change(to: .requiresApproval)
        setting.refresh()
        #expect(setting.status == .notRegistered)

        // Releasing also lets through a change that hasn't reached the
        // fake yet, so there's no need to wait for it to arrive.
        loginItem.releaseChanges()
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .on)
        #expect(loginItem.registerCount == 1)
        #expect(loginItem.unregisterCount == 0)
    }

    @Test("A new change clears the last failure at once")
    func newChangeClearsFailure() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        let setting = LaunchAtLogin(loginItem: loginItem)
        loginItem.failNextChange(with: .failed(code: 7))
        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.failure != nil)

        loginItem.holdChanges()
        setting.setOn(true)
        #expect(setting.failure == nil)
        #expect(setting.state == .on)
        loginItem.releaseChanges()
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .on)
    }

    // MARK: Failures

    @Test("Turning it on fails: off, and says why")
    func turnOnFails() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .invalidSignature)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(!setting.isOn)
        #expect(setting.state == .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: .invalidSignature)))
    }

    @Test("Turning it off fails: still on, and says why")
    func turnOffFails() async {
        let loginItem = FakeLoginItem(status: .enabled)
        loginItem.failNextChange(with: .failed(code: 2))
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        #expect(setting.isOn)
        #expect(setting.state == .failed(LaunchAtLogin.Failure(wasTurningOn: false, error: .failed(code: 2))))
    }

    @Test("Refused because the user turned Ruta off in System Settings: needs approval")
    func deniedByUser() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .requiresApproval)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .needsApproval)
        #expect(setting.failure?.error == .requiresApproval)
    }

    @Test("An error that left Ruta where the user wanted it isn't a failure")
    func errorButDone() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        let setting = LaunchAtLogin(loginItem: loginItem)
        // Registered meanwhile (in System Settings, say), so the system
        // reports an error, but Ruta is where the user wants it.
        loginItem.change(to: .enabled)
        loginItem.failNextChange(with: .failed(code: 12))

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .on)
        #expect(setting.failure == nil)
    }

    @Test("No error, but nothing changed: a failure, so the switch never quietly flips back")
    func silentlyUnchanged() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.registerLeaves(.notRegistered)
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(!setting.isOn)
        #expect(setting.state == .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: nil)))
    }

    @Test("Trying again after a failure")
    func retry() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .failed(code: 7))
        let setting = LaunchAtLogin(loginItem: loginItem)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: .failed(code: 7))))

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(loginItem.registerCount == 2)
        #expect(setting.state == .on)
        #expect(setting.failure == nil)
    }

    // MARK: Changes made in System Settings

    @Test(
        "Refreshing picks up a change made in System Settings",
        arguments: [
            (LoginItemStatus.enabled, LoginItemStatus.notRegistered, LaunchAtLogin.State.off),
            (.notRegistered, .enabled, .on),
            // The user turned Ruta off in Login Items.
            (.enabled, .requiresApproval, .needsApproval),
            // The user allowed it.
            (.requiresApproval, .enabled, .on),
        ])
    func refresh(from before: LoginItemStatus, to after: LoginItemStatus, state: LaunchAtLogin.State) {
        let loginItem = FakeLoginItem(status: before)
        let setting = LaunchAtLogin(loginItem: loginItem)

        loginItem.change(to: after)
        #expect(setting.status == before)
        setting.refresh()
        #expect(setting.status == after)
        #expect(setting.state == state)
    }

    @Test("Approving in System Settings after a refusal clears it")
    func approvedAfterRefusal() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .requiresApproval)
        let setting = LaunchAtLogin(loginItem: loginItem)
        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .needsApproval)

        loginItem.change(to: .enabled)
        setting.refresh()
        #expect(setting.state == .on)
        #expect(setting.failure == nil)
    }

    @Test("Refreshing with nothing changed keeps the failure: it's still true")
    func refreshKeepsFailure() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .invalidSignature)
        let setting = LaunchAtLogin(loginItem: loginItem)
        setting.setOn(true)
        await waitUntil { !setting.isChanging }

        setting.refresh()
        #expect(setting.state == .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: .invalidSignature)))
    }

    @Test("A change in System Settings clears a failure it makes out of date")
    func refreshClearsFailure() async {
        let loginItem = FakeLoginItem(status: .enabled)
        loginItem.failNextChange(with: .failed(code: 2))
        let setting = LaunchAtLogin(loginItem: loginItem)
        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        #expect(setting.failure != nil)

        // The user removed Ruta in Login Items instead.
        loginItem.change(to: .notRegistered)
        setting.refresh()
        #expect(setting.state == .off)
        #expect(setting.failure == nil)
    }

    // MARK: A visit to Login Items

    /// A setting that needs approval, with the user sent to Login Items and
    /// not back yet.
    func visiting(from status: LoginItemStatus = .requiresApproval) -> (FakeLoginItem, LaunchAtLogin) {
        let loginItem = FakeLoginItem(status: status)
        let setting = LaunchAtLogin(loginItem: loginItem)
        setting.openLoginItemsSettings()
        return (loginItem, setting)
    }

    @Test("Until the user is back from Login Items, the line stays as it was")
    func visitUnderWay() {
        let (loginItem, setting) = visiting()
        #expect(loginItem.settingsOpenCount == 1)
        #expect(setting.state == .needsApproval)
    }

    @Test("Back from Login Items having allowed Ruta: allowed, and on")
    func backAllowed() {
        let (loginItem, setting) = visiting()
        loginItem.change(to: .enabled)
        setting.refresh()
        #expect(setting.state == .allowed)
        #expect(setting.isOn)
    }

    @Test("Back from Login Items without allowing Ruta: still needs approval, not the same line as before")
    func backStillNeedsApproval() {
        let (_, setting) = visiting()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)
        #expect(setting.isOn)
    }

    @Test("Back after a refused registration, not allowed yet: still needs approval")
    func backAfterRefusal() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        loginItem.failNextChange(with: .requiresApproval)
        let setting = LaunchAtLogin(loginItem: loginItem)
        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .needsApproval)

        setting.openLoginItemsSettings()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)

        // Allowed this time: the refusal is out of date.
        setting.openLoginItemsSettings()
        loginItem.change(to: .enabled)
        setting.refresh()
        #expect(setting.state == .allowed)
        #expect(setting.failure == nil)
    }

    @Test("The outcome survives several views refreshing at once, and later refreshes that find nothing new")
    func outcomeSurvivesRefreshes() {
        let (_, setting) = visiting()
        setting.refresh()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)

        let (loginItem, allowed) = visiting()
        loginItem.change(to: .enabled)
        allowed.refresh()
        allowed.refresh()
        #expect(allowed.state == .allowed)
    }

    @Test("Going again shows the instruction until the user is back, so a second return changes the screen too")
    func secondVisit() {
        let (_, setting) = visiting()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)

        setting.openLoginItemsSettings()
        #expect(setting.state == .needsApproval)
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)
    }

    @Test("Allowing Ruta after a \"still\" line, without the button, is still the end of that visit")
    func allowedLater() {
        let (loginItem, setting) = visiting()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)

        loginItem.change(to: .enabled)
        setting.refresh()
        #expect(setting.state == .allowed)
    }

    @Test("A later change in Login Items other than allowing Ruta ends the outcome")
    func laterChangeEndsOutcome() {
        let (loginItem, setting) = visiting()
        loginItem.change(to: .enabled)
        setting.refresh()
        #expect(setting.state == .allowed)

        // Turned off again in Login Items: plain "needs approval", not "still".
        loginItem.change(to: .requiresApproval)
        setting.refresh()
        #expect(setting.state == .needsApproval)
    }

    @Test("A change the user asks for ends the outcome")
    func changeEndsOutcome() async {
        let (_, setting) = visiting()
        setting.refresh()
        #expect(setting.state == .stillNeedsApproval)

        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .off)

        setting.setOn(true)
        await waitUntil { !setting.isChanging }
        #expect(setting.state == .on)
    }

    @Test("A change asked for while the user is away cancels the visit")
    func changeCancelsVisit() async {
        let (_, setting) = visiting()
        setting.setOn(false)
        await waitUntil { !setting.isChanging }
        setting.refresh()
        #expect(setting.state == .off)
    }

    @Test(
        "Opening Login Items when nothing waits for approval isn't a visit to report on",
        arguments: [LoginItemStatus.enabled, .notRegistered])
    func notAVisit(status: LoginItemStatus) {
        let (loginItem, setting) = visiting(from: status)
        setting.refresh()
        #expect(loginItem.settingsOpenCount == 1)
        #expect(setting.state == (status == .enabled ? .on : .off))
    }
}
