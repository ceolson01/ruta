import RutaCore
import Testing

@testable import RutaFeatures

@Suite("App picker model")
struct AppPickerModelTests {
    static let safari = PickableApp(bundleID: "com.apple.Safari", name: "Safari", windowCount: 3)
    static let terminal = PickableApp(bundleID: "com.apple.Terminal", name: "Terminal", windowCount: 2)
    static let notes = PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 1)
    static let resume = PickableApp(bundleID: "com.example.Resume", name: "Résumé Builder", windowCount: 1)
    static let apps = [safari, terminal, notes, resume]

    /// A model offering `apps`, with `checked` checked in that order.
    func model(_ apps: [PickableApp] = Self.apps, checked: [PickableApp] = []) -> AppPickerModel {
        let model = AppPickerModel()
        model.showApps(apps)
        for app in checked {
            model.toggle(app.id)
        }
        return model
    }

    // MARK: Loading

    @Test("Before the windows load: loading, nothing on offer, the initial checks kept")
    func loading() {
        let model = AppPickerModel(checkedIDs: [Self.notes.id])
        #expect(model.phase == .loading)
        #expect(model.apps.isEmpty)
        #expect(model.checkedIDs == [Self.notes.id])
        #expect(model.checkedApps.isEmpty)
        #expect(model.appsToTile.isEmpty)
    }

    @Test("Loading keeps the checks that are on offer and highlights the first app")
    func showApps() {
        let model = AppPickerModel(checkedIDs: ["com.example.Quit", Self.notes.id, Self.safari.id])
        model.showApps(Self.apps)
        #expect(model.phase == .ready)
        #expect(model.checkedIDs == [Self.notes.id, Self.safari.id])
        #expect(model.highlightedID == Self.safari.id)
    }

    @Test("Missing access keeps the checks for another time")
    func accessMissing() {
        let model = AppPickerModel(checkedIDs: [Self.notes.id])
        model.showAccessMissing()
        #expect(model.phase == .accessMissing)
        #expect(model.checkedIDs == [Self.notes.id])
    }

    @Test("Nothing on offer: no highlight and nothing to tile")
    func nothingOnOffer() {
        let model = model([])
        #expect(model.phase == .ready)
        #expect(model.highlightedID == nil)
        #expect(model.press(.confirm, in: .textField) == .handled)
    }

    // MARK: Filter

    @Test("The filter matches any part of a name, ignoring case, diacritics and surrounding spaces")
    func filter() {
        let model = model()
        model.query = "RESUME"
        #expect(model.visibleApps == [Self.resume])
        model.query = "erm"
        #expect(model.visibleApps == [Self.terminal])
        model.query = "  saf "
        #expect(model.visibleApps == [Self.safari])
        model.query = " "
        #expect(model.visibleApps == Self.apps)
    }

    @Test("Changing the filter highlights the first match, or nothing when none match")
    func filterMovesHighlight() {
        let model = model()
        model.query = "t"
        #expect(model.highlightedID == Self.terminal.id)
        model.query = "Photoshop"
        #expect(model.highlightedID == nil)
        model.query = ""
        #expect(model.highlightedID == Self.safari.id)
    }

    // MARK: Highlight

    @Test("Up and Down move the highlight and stop at the ends")
    func moveHighlight() {
        let model = model()
        #expect(model.press(.up, in: .textField) == .handled)
        #expect(model.highlightedID == Self.safari.id)
        for _ in 0..<5 {
            _ = model.press(.down, in: .textField)
        }
        #expect(model.highlightedID == Self.resume.id)
        _ = model.press(.up, in: .textField)
        #expect(model.highlightedID == Self.notes.id)
    }

    @Test("The highlight moves among the visible apps only")
    func moveHighlightFiltered() {
        let model = model()
        model.query = "e"  // Terminal, Notes, Résumé Builder
        _ = model.press(.down, in: .textField)
        #expect(model.highlightedID == Self.notes.id)
        model.query = "Photoshop"
        _ = model.press(.down, in: .textField)
        #expect(model.highlightedID == nil)
    }

    // MARK: Checks

    @Test("Checks keep the order they were made in, which the rows show")
    func checkOrder() {
        let model = model(checked: [Self.notes, Self.safari, Self.terminal])
        #expect(model.checkedIDs == [Self.notes.id, Self.safari.id, Self.terminal.id])
        #expect(model.checkPosition(of: Self.safari.id) == 2)
        #expect(model.checkPosition(of: Self.resume.id) == nil)

        model.toggle(Self.safari.id)
        #expect(model.checkedIDs == [Self.notes.id, Self.terminal.id])
        #expect(model.checkPosition(of: Self.terminal.id) == 2)
    }

    @Test("Checking an app highlights it, so the keyboard carries on from there")
    func toggleHighlights() {
        let model = model()
        model.toggle(Self.notes.id)
        #expect(model.highlightedID == Self.notes.id)
    }

    @Test("An app the filter hides can't be toggled")
    func toggleHidden() {
        let model = model()
        model.query = "Saf"
        model.toggle(Self.notes.id)
        #expect(model.checkedIDs.isEmpty)
    }

    @Test("Filtering never unchecks: filter, check, and filter again")
    func checksSurviveFiltering() {
        let model = model()
        model.query = "saf"
        _ = model.press(.space, in: .textField)
        model.query = "term"
        _ = model.press(.space, in: .textField)
        model.query = ""
        #expect(model.checkedIDs == [Self.safari.id, Self.terminal.id])
    }

    @Test("Space toggles the highlighted app, and does nothing with no app highlighted")
    func space() {
        let model = model()
        _ = model.press(.down, in: .textField)
        #expect(model.press(.space, in: .textField) == .handled)
        #expect(model.checkedIDs == [Self.terminal.id])
        #expect(model.press(.space, in: .textField) == .handled)
        #expect(model.checkedIDs.isEmpty)

        model.query = "Photoshop"
        #expect(model.press(.space, in: .textField) == .handled)
        #expect(model.checkedIDs.isEmpty)
    }

    // MARK: What Return tiles

    @Test("Return tiles the checked apps in check order")
    func confirmTilesChecked() {
        let model = model(checked: [Self.terminal, Self.safari])
        #expect(model.press(.confirm, in: .textField) == .tile)
        #expect(model.appsToTile == [Self.terminal.bundleID, Self.safari.bundleID])
    }

    @Test("With nothing checked, Return tiles the highlighted app")
    func confirmTilesHighlighted() {
        let model = model()
        model.query = "note"
        #expect(model.press(.confirm, in: .textField) == .tile)
        #expect(model.appsToTile == [Self.notes.bundleID])
    }

    @Test("Checked apps the filter hides are still tiled")
    func confirmTilesHiddenChecks() {
        let model = model(checked: [Self.terminal, Self.notes])
        model.query = "Photoshop"
        #expect(model.press(.confirm, in: .textField) == .tile)
        #expect(model.appsToTile == [Self.terminal.bundleID, Self.notes.bundleID])
    }

    @Test("Return with nothing to tile is the picker's, and does nothing")
    func confirmNothing() {
        let model = model()
        model.query = "Photoshop"
        #expect(model.appsToTile.isEmpty)
        #expect(model.press(.confirm, in: .textField) == .handled)
    }

    // MARK: Escape

    @Test("Escape clears the filter first, then closes")
    func escapeClearsThenCloses() {
        let model = model()
        model.query = "term"
        #expect(model.press(.cancel, in: .textField) == .handled)
        #expect(model.query.isEmpty)
        #expect(model.highlightedID == Self.safari.id)
        #expect(model.press(.cancel, in: .textField) == .close)
    }

    // MARK: Focus

    @Test("With a button focused, Space presses it instead")
    func focusedControlTakesSpace() {
        let model = model(checked: [Self.safari])
        #expect(model.press(.space, in: .control) == .passThrough)
        #expect(model.checkedIDs == [Self.safari.id])

        model.beginNamingGroup()
        model.groupName = "Web"
        #expect(model.press(.space, in: .control) == .passThrough)
        #expect(model.isNamingGroup)
    }

    @Test("With a button focused, Return still tiles or saves the group")
    func focusedControlLeavesReturn() {
        let model = model(checked: [Self.safari])
        #expect(model.press(.confirm, in: .control) == .tile)

        model.beginNamingGroup()
        model.groupName = "Web"
        #expect(model.press(.confirm, in: .control) == .saveGroup)
    }

    @Test("With a button focused, the arrows and Escape still belong to the picker")
    func focusedControlLeavesArrowsAndEscape() {
        let model = model()
        #expect(model.press(.down, in: .control) == .handled)
        #expect(model.highlightedID == Self.terminal.id)
        model.query = "t"
        #expect(model.press(.cancel, in: .control) == .handled)
        #expect(model.query.isEmpty)
        #expect(model.press(.cancel, in: .control) == .close)
    }

    // MARK: Naming a group

    @Test("Naming a group needs a checked app")
    func beginNamingNeedsChecks() {
        let model = model()
        model.beginNamingGroup()
        #expect(!model.isNamingGroup)
    }

    @Test("Saving needs a name that isn't blank")
    func canSaveGroup() {
        let model = model(checked: [Self.safari])
        #expect(!model.canSaveGroup)
        model.beginNamingGroup()
        #expect(!model.canSaveGroup)
        model.groupName = "   "
        #expect(!model.canSaveGroup)
        #expect(model.finishNamingGroup() == nil)
        #expect(model.isNamingGroup)
        model.groupName = "Web"
        #expect(model.canSaveGroup)
    }

    @Test("The saved group has the checked apps in check order, under the trimmed name")
    func finishNaming() throws {
        let model = model(checked: [Self.terminal, Self.safari])
        model.beginNamingGroup()
        model.groupName = "  Coding "
        let group = try #require(model.finishNamingGroup())
        #expect(group.name == "Coding")
        #expect(
            group.apps == [
                AppIdentity(bundleID: Self.terminal.bundleID, name: Self.terminal.name),
                AppIdentity(bundleID: Self.safari.bundleID, name: Self.safari.name),
            ])
        #expect(!model.isNamingGroup)
        #expect(model.savedGroupName == "Coding")
    }

    @Test("After saving, the picker stays on the same apps, and Return tiles them")
    func saveThenTile() {
        let model = model(checked: [Self.terminal, Self.safari])
        model.beginNamingGroup()
        model.groupName = "Coding"
        _ = model.finishNamingGroup()
        #expect(model.press(.confirm, in: .textField) == .tile)
        #expect(model.appsToTile == [Self.terminal.bundleID, Self.safari.bundleID])
    }

    @Test("The saved confirmation goes when the checks change or another group starts")
    func savedNameCleared() {
        let model = model(checked: [Self.safari])
        model.beginNamingGroup()
        model.groupName = "Web"
        _ = model.finishNamingGroup()
        model.toggle(Self.notes.id)
        #expect(model.savedGroupName == nil)

        model.beginNamingGroup()
        model.groupName = "Reading"
        _ = model.finishNamingGroup()
        model.beginNamingGroup()
        #expect(model.savedGroupName == nil)
        #expect(model.groupName.isEmpty)
    }

    @Test("While naming, Space and the arrows belong to the name field", arguments: [AppPickerKey.space, .up, .down])
    func namingPassesThrough(key: AppPickerKey) {
        let model = model(checked: [Self.safari])
        model.beginNamingGroup()
        #expect(model.press(key, in: .textField) == .passThrough)
        #expect(model.checkedIDs == [Self.safari.id])
        #expect(model.highlightedID == Self.safari.id)
    }

    @Test("While naming, Return saves once there's a name")
    func namingConfirm() {
        let model = model(checked: [Self.safari])
        model.beginNamingGroup()
        #expect(model.press(.confirm, in: .textField) == .handled)
        model.groupName = "Web"
        #expect(model.press(.confirm, in: .textField) == .saveGroup)
    }

    @Test("While naming, Escape goes back to the list instead of closing or clearing the filter")
    func namingCancel() {
        let model = model(checked: [Self.safari])
        model.query = "saf"
        model.beginNamingGroup()
        #expect(model.press(.cancel, in: .textField) == .handled)
        #expect(!model.isNamingGroup)
        #expect(model.query == "saf")
    }
}
