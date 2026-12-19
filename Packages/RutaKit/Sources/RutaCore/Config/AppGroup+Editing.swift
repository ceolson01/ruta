import Foundation

/// List-editing rules for app groups, kept free of UI and storage so the
/// views stay thin and the rules live in one place, with tests.
///
/// Every operation is a plain mutation of a value. Settings runs them inside
/// `ConfigController.update(_:)`, which saves the result, and which may run
/// a change twice: once at once, and again on top of the config file if the
/// file hadn't loaded yet. So each operation names what it changes (a group
/// by its id, an app by its bundle identifier) and copes with a list that
/// isn't the one the user saw: an unknown id or an offset past the end
/// changes nothing rather than crashing.
///
/// Deleting a group is not here: it goes through the app's
/// `HotkeyCatalog.deleteGroup(_:)`, which also erases the group's stored
/// shortcut.
extension [AppGroup] {
    /// The name given to a group before the user renames it.
    public static let defaultGroupName = "New Group"

    /// A name starting from ``defaultGroupName`` that no group uses yet:
    /// "New Group", "New Group 2", "New Group 3", and so on.
    ///
    /// Names are compared ignoring case, so the list never shows two groups
    /// that look the same.
    public var uniqueDefaultName: String {
        let taken = Set(map { $0.name.lowercased() })
        var candidate = Self.defaultGroupName
        var number = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(Self.defaultGroupName) \(number)"
            number += 1
        }
        return candidate
    }

    /// Appends an empty group with `id` and a unique default name. Does
    /// nothing if a group with `id` is already in the list.
    ///
    /// The caller chooses the id, outside the change, so it can select the
    /// group and so making the change again adds the same group: a fresh id
    /// on each run would leave the selection pointing at a group that
    /// doesn't exist. The name is still worked out here, against the groups
    /// the change actually lands on.
    public mutating func addGroup(id: AppGroup.ID) {
        guard !contains(where: { $0.id == id }) else { return }
        append(AppGroup(id: id, name: uniqueDefaultName, apps: []))
    }

    /// Moves the groups at `source` to `destination`, with the offsets
    /// SwiftUI's `onMove` provides. The order is the order of the Groups
    /// menu and of the default shortcuts new groups are offered.
    public mutating func moveGroups(from source: IndexSet, to destination: Int) {
        move(fromOffsets: source, toOffset: destination)
    }

    /// Changes the group with `id` in place. Does nothing for an unknown id,
    /// which can happen if the config is edited elsewhere while a view is open.
    public mutating func updateGroup(id: AppGroup.ID, _ transform: (inout AppGroup) -> Void) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        transform(&self[index])
    }
}

extension AppGroup {
    /// Whether the group already contains the app with `bundleID`.
    public func contains(bundleID: String) -> Bool {
        apps.contains { $0.bundleID == bundleID }
    }

    /// Appends `newApps` in order, skipping any whose bundle identifier is
    /// already in the group (or repeated within `newApps`).
    ///
    /// Bundle identifiers are what matching uses, so they decide what counts
    /// as a repeat, not names. ``RutaConfig/validated()`` holds a hand-edited
    /// file to the same rule.
    public mutating func addApps(_ newApps: [AppIdentity]) {
        for app in newApps where !contains(bundleID: app.bundleID) {
            apps.append(app)
        }
    }

    /// Removes the apps with the given bundle identifiers.
    public mutating func removeApps(withBundleIDs bundleIDs: Set<String>) {
        apps.removeAll { bundleIDs.contains($0.bundleID) }
    }

    /// Moves the apps at `source` to `destination`, with the offsets
    /// SwiftUI's `onMove` provides. The order is the tiling order.
    public mutating func moveApps(from source: IndexSet, to destination: Int) {
        apps.move(fromOffsets: source, toOffset: destination)
    }
}

extension Array {
    /// Moves the elements at `source` so they sit, in their current order,
    /// just before the element that was at `destination` (or at the end when
    /// `destination` is `count`). The same contract as SwiftUI's
    /// `move(fromOffsets:toOffset:)`, which RutaCore can't import.
    ///
    /// Offsets outside the array are ignored and `destination` is kept within
    /// it, so a move worked out against a list that has since changed (see
    /// the replay note on the editing helpers above) can't crash.
    fileprivate mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.filteredIndexSet { indices.contains($0) }
        guard !moving.isEmpty else { return }
        let destination = Swift.min(Swift.max(destination, 0), count)
        let elements = moving.map { self[$0] }
        // Taking the moved elements out shifts everything after them down,
        // so the insertion point moves down by those that were before it.
        let insertion = destination - moving.count(in: 0..<destination)
        for offset in moving.reversed() {
            remove(at: offset)
        }
        insert(contentsOf: elements, at: insertion)
    }
}
