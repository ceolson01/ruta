import Foundation
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Group shortcut names")
struct GroupShortcutNamesTests {
    /// A name the test can inspect: which group it's for, and the default
    /// digit it was made with. Like `KeyboardShortcuts.Name`, two names for
    /// the same group with different defaults are different values.
    struct Name: Hashable {
        let group: AppGroup.ID
        let defaultDigit: Int?
    }

    let groups = (0..<12).map { _ in UUID() }

    /// Runs one update and records every name made.
    func update(
        _ names: inout GroupShortcutNames<Name>, with groups: [AppGroup.ID], takenDigits: Set<Int> = [],
        made: inout [Name], asked: inout [Int]
    ) -> [Name] {
        names.names(for: groups) { group, digit in
            let name = Name(group: group, defaultDigit: digit)
            made.append(name)
            return name
        } isDigitTaken: { digit in
            asked.append(digit)
            return takenDigits.contains(digit)
        }
    }

    /// Runs one update, ignoring what was made and asked.
    func update(
        _ names: inout GroupShortcutNames<Name>, with groups: [AppGroup.ID], takenDigits: Set<Int> = []
    ) -> [Name] {
        var made: [Name] = []
        var asked: [Int] = []
        return update(&names, with: groups, takenDigits: takenDigits, made: &made, asked: &asked)
    }

    @Test("Groups that existed at launch get names without defaults, and nothing is asked")
    func initialGroups() {
        var names = GroupShortcutNames<Name>()
        var made: [Name] = []
        var asked: [Int] = []
        let result = update(&names, with: Array(groups.prefix(3)), made: &made, asked: &asked)
        #expect(result == groups.prefix(3).map { Name(group: $0, defaultDigit: nil) })
        #expect(made == result)
        #expect(asked.isEmpty)
    }

    @Test("A group created later is offered Ctrl+Opt+<its position>")
    func newGroupDefault() {
        var names = GroupShortcutNames<Name>()
        _ = update(&names, with: Array(groups.prefix(2)))
        let result = update(&names, with: Array(groups.prefix(3)))
        #expect(result[2] == Name(group: groups[2], defaultDigit: 3))
    }

    @Test("A taken combination isn't offered")
    func takenDigit() {
        var names = GroupShortcutNames<Name>()
        _ = update(&names, with: [])
        var made: [Name] = []
        var asked: [Int] = []
        let result = update(&names, with: Array(groups.prefix(2)), takenDigits: [1], made: &made, asked: &asked)
        #expect(result == [Name(group: groups[0], defaultDigit: nil), Name(group: groups[1], defaultDigit: 2)])
        #expect(asked == [1, 2])
    }

    @Test("Only the first nine positions are offered a digit")
    func onlyNine() {
        var names = GroupShortcutNames<Name>()
        _ = update(&names, with: [])
        let result = update(&names, with: Array(groups.prefix(11)))
        #expect(result.map(\.defaultDigit) == [1, 2, 3, 4, 5, 6, 7, 8, 9, nil, nil])
    }

    @Test("A group keeps its name across updates: it's made once")
    func keepsName() {
        var names = GroupShortcutNames<Name>()
        let first = update(&names, with: Array(groups.prefix(2)))
        var made: [Name] = []
        var asked: [Int] = []
        let reordered = update(&names, with: [groups[1], groups[0]], made: &made, asked: &asked)
        #expect(reordered == [first[1], first[0]])
        #expect(made.isEmpty)
        #expect(asked.isEmpty)
    }

    @Test("A group missing for a while keeps its name, and isn't offered a default when it's back")
    func missingThenBack() {
        var names = GroupShortcutNames<Name>()
        let first = update(&names, with: Array(groups.prefix(2)))
        // A hand edit that didn't parse: the groups vanish from the config.
        #expect(update(&names, with: []).isEmpty)
        #expect(Set(names.allNames) == Set(first))

        var made: [Name] = []
        var asked: [Int] = []
        #expect(update(&names, with: Array(groups.prefix(2)), made: &made, asked: &asked) == first)
        #expect(made.isEmpty)
    }

    @Test("Deleting a group hands back its name, and a group with that ID is then new")
    func delete() {
        var names = GroupShortcutNames<Name>()
        let first = update(&names, with: Array(groups.prefix(2)))
        #expect(names.delete(groups[0]) == first[0])
        #expect(names.delete(groups[0]) == nil)
        #expect(names.allNames == [first[1]])

        let again = update(&names, with: Array(groups.prefix(2)))
        #expect(again[0] == Name(group: groups[0], defaultDigit: 1))
        #expect(again[1] == first[1])
    }
}
