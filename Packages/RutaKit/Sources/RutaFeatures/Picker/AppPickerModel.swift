import Foundation
import Observation
import RutaCore

/// The app picker's state and rules: the apps on offer, the filter, the
/// highlighted row, and which apps are checked, in what order.
///
/// It has no AppKit dependency. The app's picker controller reads the
/// windows and carries out what the model asks for (a ``KeyResponse``), and
/// the picker's views draw it, so every rule here is a plain function of the
/// state.
///
/// ## Rules
/// - **Filter.** ``query`` matches app names the way Finder's search does,
///   ignoring case and diacritics. Changing it highlights the first match,
///   so typing part of a name and pressing Return tiles that app. Space
///   checks apps instead of typing, so a filter has no spaces unless pasted;
///   any part of a name is enough to find it.
/// - **Highlight.** Always on a visible app, or nil when none is visible.
///   Up and Down move it and stop at the ends.
/// - **Checks.** Kept in the order the apps were checked, which is the order
///   their windows fill the grid. Filtering hides rows but never unchecks
///   them, so the user can filter, check, and filter again.
/// - **What Return tiles.** The checked apps, or the highlighted app when
///   none is checked (``appsToTile``). Checked apps the filter hides are
///   tiled too: the filter only finds apps, it doesn't choose them.
/// - **Escape.** Clears the filter first, so a mistyped filter costs one
///   key, and closes the picker only once the filter is empty.
/// - **Naming a group.** While the user types a group name, Space and the
///   arrows belong to the name field, Return saves, and Escape goes back to
///   the list instead of closing. The picker stays open after saving, so
///   Return can tile the same apps right away.
/// - **Focus.** Space and Return act on the picker only while a text field
///   has focus (``AppPickerFocus``). When the user has tabbed to a button,
///   they press that button instead.
@Observable
public final class AppPickerModel {
    /// Where the picker is in reading the windows.
    public enum Phase: Hashable, Sendable {
        /// The windows are being read.
        case loading
        /// Ruta has no Accessibility access, so it can't see any windows.
        case accessMissing
        /// The apps are known. ``AppPickerModel/apps`` may still be empty,
        /// when there's nothing to tile.
        case ready
    }

    /// What a key press asks of the picker beyond the changes the model
    /// makes itself.
    public enum KeyResponse: Hashable, Sendable {
        /// The key isn't the picker's: the view with focus gets it, such as
        /// a space typed into a group name, or Space pressing a button.
        case passThrough
        /// The model has dealt with the key, or deliberately ignores it
        /// (Return with nothing to tile). The view with focus mustn't get it.
        case handled
        /// Tile ``AppPickerModel/appsToTile`` and close.
        case tile
        /// Save the group being named (``AppPickerModel/finishNamingGroup()``).
        case saveGroup
        /// Close without doing anything.
        case close
    }

    /// Where the picker is in reading the windows.
    public private(set) var phase: Phase = .loading

    /// Every app on offer, in the order
    /// ``PickableApp/apps(owning:ignoring:on:)`` gives them. Empty until
    /// ``showApps(_:)``.
    public private(set) var apps: [PickableApp] = []

    /// The filter typed into the search field. See "Filter" above.
    public var query = "" {
        didSet {
            if query != oldValue {
                highlightedID = visibleApps.first?.id
            }
        }
    }

    /// The app Space toggles and, with nothing checked, Return tiles.
    public private(set) var highlightedID: PickableApp.ID?

    /// The checked apps, in the order they were checked.
    ///
    /// Until the apps load this holds the checks the model was created with,
    /// unconfirmed, so closing the picker before then doesn't forget them.
    public private(set) var checkedIDs: [PickableApp.ID]

    /// Whether the user is typing a name for a new group.
    public private(set) var isNamingGroup = false

    /// The name typed for the new group.
    public var groupName = ""

    /// The group saved last, to confirm it. Cleared when the checks change or
    /// another group is started, so it never describes other apps.
    public private(set) var savedGroupName: String?

    /// - Parameter checkedIDs: The apps to start checked, such as the ones
    ///   checked when the picker last closed. Those not on offer once the
    ///   apps load are dropped.
    public init(checkedIDs: [PickableApp.ID] = []) {
        self.checkedIDs = checkedIDs
    }

    // MARK: Derived state

    /// The apps that match ``query``, in ``apps`` order.
    public var visibleApps: [PickableApp] {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !filter.isEmpty else { return apps }
        return apps.filter { $0.name.localizedStandardContains(filter) }
    }

    /// The highlighted app, if any.
    public var highlightedApp: PickableApp? {
        highlightedID.flatMap(app(withID:))
    }

    /// The checked apps that are on offer, in the order they were checked.
    public var checkedApps: [PickableApp] {
        checkedIDs.compactMap(app(withID:))
    }

    /// The bundle identifiers Return tiles, in the order their windows fill
    /// the grid: the checked apps, or else the highlighted one. Empty when
    /// there's nothing to tile.
    public var appsToTile: [String] {
        let checked = checkedApps
        if !checked.isEmpty {
            return checked.map(\.bundleID)
        }
        return highlightedApp.map { [$0.bundleID] } ?? []
    }

    /// Where the app comes in the check order, starting at 1, or nil when
    /// it isn't checked. Rows show it, because it's the order the grid fills.
    public func checkPosition(of id: PickableApp.ID) -> Int? {
        checkedIDs.firstIndex(of: id).map { $0 + 1 }
    }

    /// Whether ``finishNamingGroup()`` would save a group: there's a name and
    /// at least one checked app.
    public var canSaveGroup: Bool {
        isNamingGroup && !trimmedGroupName.isEmpty && !checkedApps.isEmpty
    }

    // MARK: Loading

    /// Offers `apps`, keeps the checks that are among them, and highlights
    /// the first visible app.
    public func showApps(_ apps: [PickableApp]) {
        self.apps = apps
        let offered = Set(apps.map(\.id))
        checkedIDs = checkedIDs.filter(offered.contains)
        highlightedID = visibleApps.first?.id
        phase = .ready
    }

    /// Shows that the windows can't be read without Accessibility access.
    /// The checks stay as they are, to be confirmed another time.
    public func showAccessMissing() {
        phase = .accessMissing
    }

    // MARK: Selection

    /// Moves the highlight `offset` rows down (up when negative), stopping
    /// at the first and last visible app.
    public func moveHighlight(by offset: Int) {
        let visible = visibleApps
        guard !visible.isEmpty else { return }
        let current = highlightedID.flatMap { id in visible.firstIndex { $0.id == id } } ?? 0
        let target = min(max(current + offset, 0), visible.count - 1)
        highlightedID = visible[target].id
    }

    /// Checks the app, or unchecks it if it's checked, and highlights it so
    /// the keyboard carries on from there. Does nothing for an app that
    /// isn't visible.
    public func toggle(_ id: PickableApp.ID) {
        guard visibleApps.contains(where: { $0.id == id }) else { return }
        highlightedID = id
        if let index = checkedIDs.firstIndex(of: id) {
            checkedIDs.remove(at: index)
        } else {
            checkedIDs.append(id)
        }
        savedGroupName = nil
    }

    // MARK: Naming a group

    /// Starts naming a new group of the checked apps. Does nothing when no
    /// app is checked.
    public func beginNamingGroup() {
        guard !checkedApps.isEmpty else { return }
        groupName = ""
        savedGroupName = nil
        isNamingGroup = true
    }

    /// Goes back to the list without saving.
    public func cancelNamingGroup() {
        isNamingGroup = false
    }

    /// Ends naming and returns the group to save: the checked apps, in check
    /// order, under the name without surrounding spaces. Nil, still naming,
    /// when ``canSaveGroup`` is false.
    public func finishNamingGroup() -> AppGroup? {
        guard canSaveGroup else { return nil }
        let name = trimmedGroupName
        let members = checkedApps.map { AppIdentity(bundleID: $0.bundleID, name: $0.name) }
        isNamingGroup = false
        savedGroupName = name
        return AppGroup(name: name, apps: members)
    }

    // MARK: Keys

    /// Carries out what `key` does in the current state (see "Rules" above)
    /// and says what's left for the picker to do.
    ///
    /// - Parameters:
    ///   - key: The key the user pressed.
    ///   - focus: What had keyboard focus when they pressed it.
    public func press(_ key: AppPickerKey, in focus: AppPickerFocus) -> KeyResponse {
        // A focused button takes Space, as everywhere in macOS. Return stays
        // the picker's: in macOS it presses the window's default button, never
        // the focused one, so passing it through would make it do nothing.
        if focus == .control, key == .space {
            return .passThrough
        }
        if isNamingGroup {
            switch key {
            case .confirm: return canSaveGroup ? .saveGroup : .handled
            case .cancel:
                cancelNamingGroup()
                return .handled
            case .up, .down, .space: return .passThrough
            }
        }
        switch key {
        case .up:
            moveHighlight(by: -1)
            return .handled
        case .down:
            moveHighlight(by: 1)
            return .handled
        case .space:
            if let highlightedID {
                toggle(highlightedID)
            }
            return .handled
        case .confirm: return appsToTile.isEmpty ? .handled : .tile
        case .cancel:
            guard !query.isEmpty else { return .close }
            query = ""
            return .handled
        }
    }

    // MARK: Helpers

    private var trimmedGroupName: String {
        groupName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func app(withID id: PickableApp.ID) -> PickableApp? {
        apps.first { $0.id == id }
    }
}
