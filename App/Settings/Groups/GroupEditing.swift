import RutaCore
import SwiftUI

/// List-editing rules for app groups, kept free of UI and storage so the
/// views stay thin and the rules live in one place.
///
/// Every operation is a plain mutation of a value; the views run them inside
/// `ConfigController.update`, which saves the result. Deleting a group is not
/// here: it goes through `HotkeyCatalog.deleteGroup(_:)`, which also erases
/// the group's stored shortcut.
extension [AppGroup] {
    /// The name given to a group before the user renames it.
    static let defaultGroupName = "New Group"

    /// A name starting from ``defaultGroupName`` that no group uses yet:
    /// "New Group", "New Group 2", "New Group 3", and so on.
    ///
    /// Names are compared ignoring case, so the list never shows two groups
    /// that look the same.
    var uniqueDefaultName: String {
        let taken = Set(map { $0.name.lowercased() })
        var candidate = Self.defaultGroupName
        var number = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(Self.defaultGroupName) \(number)"
            number += 1
        }
        return candidate
    }

    /// Appends an empty group with `id` and a unique default name.
    ///
    /// The caller chooses the id, outside the change, so it can select the
    /// group and so making the change again adds the same group:
    /// `ConfigController.update(_:)` replays a change made before the config
    /// file has loaded, and a fresh id on each run would leave the selection
    /// pointing at a group that doesn't exist. The name is still worked out
    /// here, against the groups the change actually lands on.
    mutating func addGroup(id: AppGroup.ID) {
        append(AppGroup(id: id, name: uniqueDefaultName, apps: []))
    }

    /// Moves the groups at `source` to `destination`, with the offsets
    /// SwiftUI's `onMove` provides.
    mutating func moveGroups(from source: IndexSet, to destination: Int) {
        move(fromOffsets: source, toOffset: destination)
    }

    /// Changes the group with `id` in place. Does nothing for an unknown id,
    /// which can happen if the config is edited elsewhere while a view is open.
    mutating func updateGroup(id: AppGroup.ID, _ transform: (inout AppGroup) -> Void) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        transform(&self[index])
    }
}

extension AppGroup {
    /// Whether the group already contains the app with `bundleID`.
    func contains(bundleID: String) -> Bool {
        apps.contains { $0.bundleID == bundleID }
    }

    /// Appends `newApps` in order, skipping any whose bundle identifier is
    /// already in the group (or repeated within `newApps`).
    ///
    /// Bundle identifiers are what matching uses, so they decide what counts
    /// as a duplicate, not names.
    mutating func addApps(_ newApps: [AppIdentity]) {
        for app in newApps where !contains(bundleID: app.bundleID) {
            apps.append(app)
        }
    }

    /// Removes the apps with the given bundle identifiers.
    mutating func removeApps(withBundleIDs bundleIDs: Set<String>) {
        apps.removeAll { bundleIDs.contains($0.bundleID) }
    }

    /// Moves the apps at `source` to `destination`, with the offsets
    /// SwiftUI's `onMove` provides. The order is the tiling order.
    mutating func moveApps(from source: IndexSet, to destination: Int) {
        apps.move(fromOffsets: source, toOffset: destination)
    }
}
