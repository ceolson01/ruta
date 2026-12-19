import Foundation
import Testing

@testable import RutaCore

/// Samples shared by the group editing suites.
private enum Sample {
    static let terminal = AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")
    static let xcode = AppIdentity(bundleID: "com.apple.dt.Xcode", name: "Xcode")
    static let safari = AppIdentity(bundleID: "com.apple.Safari", name: "Safari")
    static let notes = AppIdentity(bundleID: "com.apple.Notes", name: "Notes")

    /// Groups named `names`, in order, with no apps.
    static func groups(_ names: String...) -> [AppGroup] {
        names.map { AppGroup(name: $0, apps: []) }
    }
}

@Suite("Group list editing")
struct GroupListEditingTests {
    @Test("The default name is the first of New Group, New Group 2, … that no group uses, ignoring case")
    func uniqueDefaultName() {
        #expect([AppGroup]().uniqueDefaultName == "New Group")
        #expect(Sample.groups("Coding").uniqueDefaultName == "New Group")
        #expect(Sample.groups("new group").uniqueDefaultName == "New Group 2")
        #expect(Sample.groups("New Group", "NEW GROUP 2", "New Group 4").uniqueDefaultName == "New Group 3")
    }

    @Test("Adding a group appends an empty one with the given id and a unique name")
    func addGroup() throws {
        var groups = Sample.groups("New Group")
        let id = UUID()
        groups.addGroup(id: id)
        let added = try #require(groups.last)
        #expect(groups.count == 2)
        #expect(added.id == id)
        #expect(added.name == "New Group 2")
        #expect(added.apps.isEmpty)
    }

    @Test("Adding a group whose id is already there changes nothing")
    func addGroupTwice() {
        var groups = Sample.groups("Coding")
        let id = UUID()
        groups.addGroup(id: id)
        let once = groups
        groups.addGroup(id: id)
        #expect(groups == once)
    }

    @Test("Updating a group changes only that group")
    func updateGroup() {
        var groups = Sample.groups("A", "B", "C")
        groups.updateGroup(id: groups[1].id) { $0.name = "Renamed" }
        #expect(groups.map(\.name) == ["A", "Renamed", "C"])
    }

    @Test("Updating a group that isn't there changes nothing")
    func updateMissingGroup() {
        var groups = Sample.groups("A", "B")
        let before = groups
        groups.updateGroup(id: UUID()) { $0.name = "Renamed" }
        #expect(groups == before)
    }

    @Test(
        "Moving groups follows SwiftUI's onMove offsets",
        arguments: [
            // (moved offsets, destination, expected order)
            ([0], 3, ["B", "C", "A", "D"]),
            ([0], 4, ["B", "C", "D", "A"]),
            ([3], 0, ["D", "A", "B", "C"]),
            ([1, 2], 4, ["A", "D", "B", "C"]),
            ([0, 2], 2, ["B", "A", "C", "D"]),
            ([1, 3], 0, ["B", "D", "A", "C"]),
            ([2], 2, ["A", "B", "C", "D"]),
            ([2], 3, ["A", "B", "C", "D"]),
        ] as [([Int], Int, [String])])
    func moveGroups(source: [Int], destination: Int, expected: [String]) {
        var groups = Sample.groups("A", "B", "C", "D")
        groups.moveGroups(from: IndexSet(source), to: destination)
        #expect(groups.map(\.name) == expected)
    }

    @Test("A move worked out against a longer list ignores offsets past the end and keeps the destination in range")
    func moveOutOfRange() {
        var groups = Sample.groups("A", "B", "C")
        groups.moveGroups(from: IndexSet([0, 7]), to: 9)
        #expect(groups.map(\.name) == ["B", "C", "A"])

        groups.moveGroups(from: IndexSet([5]), to: 0)
        #expect(groups.map(\.name) == ["B", "C", "A"])

        groups.moveGroups(from: IndexSet([2]), to: -3)
        #expect(groups.map(\.name) == ["A", "B", "C"])
    }
}

@Suite("Group app editing")
struct GroupAppEditingTests {
    @Test("Adding apps appends them in order, skipping apps already there and repeats")
    func addApps() {
        var group = AppGroup(name: "Dev", apps: [Sample.terminal])
        group.addApps([
            Sample.xcode, AppIdentity(bundleID: "com.apple.Terminal", name: "Another Terminal"), Sample.safari,
            Sample.xcode,
        ])
        #expect(group.apps == [Sample.terminal, Sample.xcode, Sample.safari])
    }

    @Test("A group contains an app by bundle identifier, whatever its name")
    func containsByBundleID() {
        let group = AppGroup(name: "Dev", apps: [Sample.terminal])
        #expect(group.contains(bundleID: "com.apple.Terminal"))
        #expect(!group.contains(bundleID: "com.apple.Safari"))
    }

    @Test("Removing apps by bundle identifier keeps the others in order, and ignores unknown ones")
    func removeApps() {
        var group = AppGroup(name: "Dev", apps: [Sample.terminal, Sample.xcode, Sample.safari, Sample.notes])
        group.removeApps(withBundleIDs: ["com.apple.dt.Xcode", "com.apple.Notes", "com.example.Missing"])
        #expect(group.apps == [Sample.terminal, Sample.safari])
    }

    @Test("Moving apps reorders the tiling order with SwiftUI's onMove offsets")
    func moveApps() {
        var group = AppGroup(name: "Dev", apps: [Sample.terminal, Sample.xcode, Sample.safari])
        group.moveApps(from: IndexSet([2]), to: 0)
        #expect(group.apps == [Sample.safari, Sample.terminal, Sample.xcode])
        group.moveApps(from: IndexSet([0]), to: 3)
        #expect(group.apps == [Sample.terminal, Sample.xcode, Sample.safari])
    }
}

@Suite("Group display name")
struct GroupDisplayNameTests {
    @Test("A named group shows its name")
    func named() {
        #expect(AppGroup(name: "Coding", apps: []).displayName == "Coding")
    }

    @Test("A group without a name, or with only spaces, shows as Untitled Group", arguments: ["", "   ", "\n\t"])
    func untitled(name: String) {
        #expect(AppGroup(name: name, apps: []).displayName == AppGroup.untitledName)
        #expect(AppGroup.untitledName == "Untitled Group")
    }

    @Test("A name is shown and stored without surrounding whitespace, keeping inner spaces")
    func cleaned() {
        #expect(AppGroup(name: "  Web  Work \n", apps: []).displayName == "Web  Work")
        #expect(AppGroup.cleanedName("  Web Work ") == "Web Work")
        #expect(AppGroup.cleanedName("Web ") == "Web")
    }
}
