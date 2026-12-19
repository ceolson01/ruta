import RutaCore

/// The policy behind saved groups' hotkeys: which groups need a shortcut
/// name, which default key combination a new group is offered, and when a
/// group's shortcut may be erased.
///
/// The app's `HotkeyCatalog` keeps one of these and does only the
/// KeyboardShortcuts calls itself. Generic over `Name` so the policy needs
/// no KeyboardShortcuts at all and is tested with a plain value type; the
/// app uses `KeyboardShortcuts.Name`.
///
/// ## One name per group
/// A group gets its name the first time it's seen and keeps it until Ruta
/// quits. KeyboardShortcuts tells names apart by their default too, so a
/// name remade with a different default would be a different name, and the
/// hotkey registered under the old one couldn't be cleared through it.
///
/// ## Defaults
/// Groups present at the first ``names(for:makeName:isDigitTaken:)`` call
/// existed before Ruta started, and keep whatever the user stored for them,
/// including no shortcut at all. A group seen later was created while Ruta
/// runs: if it's one of the first nine, it's offered Ctrl+Opt+<position>
/// (``defaultDigits``), unless that combination is already taken.
///
/// ## Erasing a shortcut
/// Only a deliberate delete erases a group's shortcut (``delete(_:)``).
/// A group missing from the config keeps its name, so it comes back with its
/// shortcut: decoding a hand-edited file is tolerant, and one mistyped
/// character can make a group vanish until the typo is fixed. Erasing its
/// shortcut then would lose the user's choice for good.
public struct GroupShortcutNames<Name: Hashable> {
    /// The digits new groups default to, by position: the first group gets
    /// Ctrl+Opt+1, the ninth Ctrl+Opt+9, and groups after that get none.
    public static var defaultDigits: ClosedRange<Int> { 1...9 }

    /// Every name made, by group: the current groups', and those of groups
    /// that are missing from the config right now but may come back.
    private var nameByGroup: [AppGroup.ID: Name] = [:]
    /// Whether the groups that existed at launch have been seen.
    private var hasSeenInitialGroups = false

    /// No names yet. The first ``names(for:makeName:isDigitTaken:)`` call
    /// sees the groups that existed at launch.
    public init() {}

    /// Every name made and not deleted, including those of groups missing
    /// from the config right now. A combination any of them stores is taken.
    public var allNames: [Name] {
        Array(nameByGroup.values)
    }

    /// The name of each of `groups`, in the same order, making names for the
    /// groups that don't have one yet.
    ///
    /// - Parameters:
    ///   - groups: The config's groups, in order.
    ///   - makeName: Makes a group's name, offering Ctrl+Opt+`defaultDigit`
    ///     by default, or no default when it's nil. Called once per group.
    ///   - isDigitTaken: Whether Ctrl+Opt+<digit> is already some hotkey's
    ///     combination. Asked only about a digit a new group could get.
    public mutating func names(
        for groups: [AppGroup.ID], makeName: (AppGroup.ID, _ defaultDigit: Int?) -> Name,
        isDigitTaken: (Int) -> Bool
    ) -> [Name] {
        let offersDefaults = hasSeenInitialGroups
        hasSeenInitialGroups = true
        return groups.enumerated().map { position, group in
            if let name = nameByGroup[group] {
                return name
            }
            let digit = position + 1
            let isOffered = offersDefaults && Self.defaultDigits.contains(digit) && !isDigitTaken(digit)
            let name = makeName(group, isOffered ? digit : nil)
            nameByGroup[group] = name
            return name
        }
    }

    /// Forgets `group`'s name because the user deleted the group, so its
    /// stored shortcut can be erased. Should a group with this ID appear
    /// again, it's new.
    ///
    /// - Returns: The group's name, if it had one: clear the shortcut through
    ///   this very value (see "One name per group" above).
    public mutating func delete(_ group: AppGroup.ID) -> Name? {
        nameByGroup.removeValue(forKey: group)
    }
}
