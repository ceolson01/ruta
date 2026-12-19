import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Marked windows", .timeLimit(.minutes(1)))
struct MarkedWindowsTests {
    let a = WindowID(rawValue: 1)
    let b = WindowID(rawValue: 2)
    let c = WindowID(rawValue: 3)

    @Test("Toggling marks and unmarks, keeping mark order")
    func toggle() {
        let marks = MarkedWindows(events: FakeEventSource())
        #expect(marks.toggle(b))
        #expect(marks.toggle(a))
        #expect(marks.toggle(c))
        #expect(marks.ids == [b, a, c])
        #expect(!marks.toggle(a))
        #expect(marks.ids == [b, c])
        #expect(marks.count == 2)
        #expect(marks.contains(b) && !marks.contains(a))
    }

    @Test("Clearing unmarks everything")
    func clear() {
        let marks = MarkedWindows(events: FakeEventSource())
        marks.toggle(a)
        marks.toggle(b)
        marks.clear()
        #expect(marks.ids.isEmpty)
    }

    @Test("A destroyed window is unmarked")
    func destroyed() async {
        let events = FakeEventSource()
        let marks = MarkedWindows(events: events)
        marks.start()
        marks.toggle(a)
        marks.toggle(b)
        marks.toggle(c)

        events.send(.windowMoved(b))
        events.send(.windowDestroyed(WindowID(rawValue: 99)))
        events.send(.windowDestroyed(b))
        await waitUntil { marks.ids == [a, c] }
        #expect(marks.ids == [a, c])
    }

    @Test("After stop, destroyed windows stay marked")
    func stopped() async {
        let events = FakeEventSource()
        let marks = MarkedWindows(events: events)
        marks.start()
        marks.toggle(a)
        marks.toggle(b)
        marks.stop()
        events.send(.windowDestroyed(a))

        // Start again and send another event: once it's handled, the earlier
        // one would have been too, had it been delivered.
        marks.start()
        events.send(.windowDestroyed(b))
        await waitUntil { !marks.contains(b) }
        #expect(marks.ids == [a])
    }
}

@Suite("Accessibility status", .timeLimit(.minutes(1)))
struct AccessibilityStatusTests {
    @Test("Starts at the current level and follows changes")
    func follows() async {
        let permissions = FakePermissions(access: .none)
        let status = AccessibilityStatus(permissions: permissions)
        #expect(status.access == .none)

        status.start()
        permissions.change(to: .someApps)
        await waitUntil { status.access == .someApps }
        permissions.change(to: .allApps)
        await waitUntil { status.access == .allApps }
        #expect(status.access == .allApps)
    }

    @Test("Asking for access shows the system prompt")
    func request() {
        let permissions = FakePermissions(access: .none)
        AccessibilityStatus(permissions: permissions).requestAccess()
        #expect(permissions.requestCount == 1)
    }
}

@Suite("Config controller", .timeLimit(.minutes(1)))
struct ConfigControllerTests {
    /// A config that differs from the defaults.
    var custom: RutaConfig {
        var config = RutaConfig()
        config.grid.maxColumns = 2
        config.ignoredBundleIDs = ["com.apple.Notes"]
        return config
    }

    @Test("Loads the saved config")
    func loads() async {
        let controller = ConfigController(store: FakeConfigStore(stored: custom))
        #expect(controller.config == .default)
        await controller.start()
        #expect(controller.config == custom)
    }

    @Test("No saved config: the defaults")
    func missingFile() async {
        let controller = ConfigController(store: FakeConfigStore())
        await controller.start()
        #expect(controller.config == .default)
    }

    @Test("A loaded config is validated")
    func validatesLoaded() async {
        var invalid = RutaConfig()
        invalid.grid.maxColumns = 0
        let controller = ConfigController(store: FakeConfigStore(stored: invalid))
        await controller.start()
        #expect(controller.config.grid.maxColumns == RutaConfig.Limits.columns.lowerBound)
    }

    @Test("A corrupt file: defaults in memory, and the file is kept until a setting changes")
    func corruptFile() async {
        let store = FakeConfigStore(isCorrupt: true)
        let controller = ConfigController(store: store)
        var saves = store.saves().makeAsyncIterator()
        await controller.start()
        #expect(controller.config == .default)

        controller.update { $0.general.showMenuBarIcon = false }
        let saved = await saves.next()
        #expect(saved?.general.showMenuBarIcon == false)
        #expect(store.saved.count == 1)
    }

    @Test("An update is validated, published and saved")
    func update() async {
        let store = FakeConfigStore()
        let controller = ConfigController(store: store)
        var saves = store.saves().makeAsyncIterator()
        await controller.start()

        controller.update { $0.grid.maxColumns = 99 }
        #expect(controller.config.grid.maxColumns == RutaConfig.Limits.columns.upperBound)
        #expect(await saves.next() == controller.config)
    }

    @Test("An update that changes nothing isn't saved")
    func noChange() async {
        let store = FakeConfigStore()
        let controller = ConfigController(store: store)
        var saves = store.saves().makeAsyncIterator()
        await controller.start()

        controller.update { $0.grid.maxColumns = RutaConfig.default.grid.maxColumns }
        controller.update { $0.grid.maxColumns = 3 }
        // Saves happen in order, so a save of the first update would come first.
        #expect(await saves.next()?.grid.maxColumns == 3)
        #expect(store.saved.count == 1)
    }

    @Test("Quick updates are saved in order, ending with the newest")
    func quickUpdates() async {
        let store = FakeConfigStore()
        let controller = ConfigController(store: store)
        await controller.start()
        var saves = store.saves().makeAsyncIterator()

        for columns in 2...5 {
            controller.update { $0.grid.maxColumns = columns }
        }
        while let saved = await saves.next(), saved.grid.maxColumns != 5 {}
        let columns = store.saved.map(\.grid.maxColumns)
        #expect(columns == columns.sorted())
        #expect(columns.last == 5)
    }

    @Test("A hand edit replaces the config without being saved back")
    func externalEdit() async {
        let store = FakeConfigStore()
        let controller = ConfigController(store: store)
        await controller.start()
        let edited = custom

        store.editExternally(edited)
        await waitUntil { controller.config == edited }
        #expect(controller.config == edited)
        #expect(store.saved.isEmpty)
    }
}
