import AppKit
import KeyboardShortcuts
import Observation
import RutaCore
import RutaFeatures

/// Every hotkey Ruta offers: one per action, plus one per saved group.
///
/// The Shortcuts settings tab lists ``entries`` by ``HotkeySection``, the menu
/// shows each command's shortcut next to it (``entry(for:)``), and
/// ``HotkeyListener`` listens to each entry's key combination.
///
/// The built-in entries have Ruta's default shortcuts:
/// halves on Ctrl+Opt+arrows, quarters on Ctrl+Opt+U/I/J/K, and so on. A
/// default only applies until the user records something else:
/// KeyboardShortcuts stores the choice in UserDefaults under the entry's
/// name.
///
/// Group entries follow the config. While started, the catalog observes
/// ``ConfigController/config`` and adds or removes entries as groups come
/// and go. A group created while Ruta runs gets Ctrl+Opt+<its position> if
/// it's one of the first nine and nothing else uses that combination.
/// Groups that already existed at launch keep whatever is stored for them,
/// including "no shortcut" if the user cleared it.
@Observable
final class HotkeyCatalog {
    /// Every entry: the built-in ones, then one per group in the config's order.
    var entries: [HotkeyEntry] { Self.standardEntries + groupEntries }

    /// One entry per saved group, in the config's order.
    private(set) var groupEntries: [HotkeyEntry] = []

    @ObservationIgnored private let configuration: ConfigController
    /// Each group's shortcut name, made once per group per launch.
    /// KeyboardShortcuts tells names apart by their default shortcut too, so
    /// a group must keep the same name value while Ruta runs.
    @ObservationIgnored private var groupNames: [AppGroup.ID: KeyboardShortcuts.Name] = [:]
    /// Whether the groups present at start have been seen. Groups that show
    /// up after that were created while Ruta runs and may get a default.
    @ObservationIgnored private var hasSeenInitialGroups = false
    /// Follows the config's groups while started.
    @ObservationIgnored private var groupUpdates: Task<Void, Never>?

    /// A catalog whose group entries follow `configuration` once started.
    init(configuration: ConfigController) {
        self.configuration = configuration
    }

    /// Stops following the config, so a released catalog leaves no task behind.
    isolated deinit {
        groupUpdates?.cancel()
    }

    /// The entry that performs `action`, for showing its shortcut in a menu.
    func entry(for action: HotkeyAction) -> HotkeyEntry? {
        entries.first { $0.action == action }
    }

    /// The entries in `section`, in display order.
    func entries(in section: HotkeySection) -> [HotkeyEntry] {
        entries.filter { $0.section == section }
    }

    // MARK: Lifecycle

    /// Starts keeping the group entries in step with the config. Does nothing
    /// if already started.
    ///
    /// Call it after ``ConfigController/start()`` has loaded the config: the
    /// groups present then are the ones that existed at launch, and must not
    /// be mistaken for new ones and handed defaults.
    func start() {
        guard groupUpdates == nil else { return }
        let configuration = configuration
        groupUpdates = Task { [weak self] in
            // Observations yields the current groups first, then every change.
            for await groups in Observations({ configuration.config.groups }) {
                guard !Task.isCancelled else { return }
                self?.update(for: groups)
            }
        }
    }

    /// Stops following the config. The entries stay as they are.
    func stop() {
        groupUpdates?.cancel()
        groupUpdates = nil
    }

    // MARK: Groups

    /// Rebuilds the group entries for `groups`: keeps each existing group's
    /// name, makes names for new groups, and forgets the shortcuts of groups
    /// that are gone.
    private func update(for groups: [AppGroup]) {
        let current = Set(groups.map(\.id))
        for (id, name) in groupNames where !current.contains(id) {
            Self.forgetShortcut(of: name)
            groupNames[id] = nil
        }

        let offersDefaults = hasSeenInitialGroups
        hasSeenInitialGroups = true
        for (position, group) in groups.enumerated() where groupNames[group.id] == nil {
            let identifier = "\(RutaCommand.tile(.group(group.id)).identifier)-\(group.id.uuidString)"
            let initial = offersDefaults ? freeDigitShortcut(at: position) : nil
            groupNames[group.id] = KeyboardShortcuts.Name(identifier, initial: initial)
        }

        let entries = groups.compactMap { group in
            groupNames[group.id].map { name in
                HotkeyEntry(
                    name: name, title: group.name.isEmpty ? "Untitled Group" : group.name,
                    symbolName: TileScope.group(group.id).symbolName, section: .groups,
                    action: .command(.tile(.group(group.id))))
            }
        }
        if entries != groupEntries {
            groupEntries = entries
        }
    }

    /// Ctrl+Opt+<position + 1> for one of the first nine groups, unless a
    /// built-in entry or another group already uses it.
    private func freeDigitShortcut(at position: Int) -> KeyboardShortcuts.Shortcut? {
        guard position < Self.digitKeys.count else { return nil }
        let digit = KeyboardShortcuts.Shortcut(Self.digitKeys[position], modifiers: Self.controlOption)
        let names = Self.standardEntries.map(\.name) + groupNames.values
        let isTaken = names.contains { KeyboardShortcuts.getShortcut(for: $0) == digit }
        return isTaken ? nil : digit
    }

    /// Removes a deleted group's stored shortcut, so its key combination is
    /// free again and UserDefaults doesn't collect names that mean nothing.
    ///
    /// Goes through `storedNames`, as KeyboardShortcuts documents for this:
    /// clearing a name that has a default would store "disabled" instead of
    /// removing it.
    private static func forgetShortcut(of name: KeyboardShortcuts.Name) {
        for stored in KeyboardShortcuts.storedNames where stored.rawValue == name.rawValue {
            KeyboardShortcuts.setShortcut(nil, for: stored)
        }
    }

    // MARK: Built-in entries

    /// The modifiers every default uses.
    private static let controlOption: NSEvent.ModifierFlags = [.control, .option]

    /// The keys groups 1–9 default to, with ``controlOption``.
    private static let digitKeys: [KeyboardShortcuts.Key] = [
        .one, .two, .three, .four, .five, .six, .seven, .eight, .nine,
    ]

    /// One entry per action, in the order Settings lists them.
    static let standardEntries: [HotkeyEntry] = [
        entry(.snap(.leftHalf), .halves, default: .leftArrow),
        entry(.snap(.rightHalf), .halves, default: .rightArrow),
        entry(.snap(.topHalf), .halves, default: .upArrow),
        entry(.snap(.bottomHalf), .halves, default: .downArrow),

        entry(.snap(.topLeft), .quarters, default: .u),
        entry(.snap(.topRight), .quarters, default: .i),
        entry(.snap(.bottomLeft), .quarters, default: .j),
        entry(.snap(.bottomRight), .quarters, default: .k),

        entry(.snap(.firstThird), .thirds, default: .d),
        entry(.snap(.centerThird), .thirds, default: .f),
        entry(.snap(.lastThird), .thirds, default: .g),
        entry(.snap(.firstTwoThirds), .thirds, default: .e),
        entry(.snap(.lastTwoThirds), .thirds, default: .t),

        entry(.snap(.maximize), .window, default: .return),
        entry(.snap(.center), .window, default: .c),
        entry(.snap(.smaller), .window, default: .minus),
        entry(.snap(.larger), .window, default: .equal),
        entry(.restore, .window, default: .delete),

        entry(.snap(.previousDisplay), .displays, default: .leftArrow, plus: .command),
        entry(.snap(.nextDisplay), .displays, default: .rightArrow, plus: .command),

        entry(.tile(.frontmostApp), .tiling, default: .a),
        entry(.tile(.allVisible), .tiling, default: .w),
        HotkeyEntry(
            name: KeyboardShortcuts.Name(
                "pick-apps", initial: KeyboardShortcuts.Shortcut(.p, modifiers: controlOption)),
            title: "Pick Apps to Tile…", symbolName: "checklist", section: .tiling, action: .showAppPicker),
        entry(.toggleMark, .tiling, default: .m),
        entry(.tile(.marked), .tiling, default: .m, plus: .shift),
        entry(.clearMarks, .tiling, default: nil),
        entry(.undoLayout, .tiling, default: .z),
    ]

    /// An entry for `command`, named by its identifier, defaulting to
    /// Ctrl+Opt (plus `extra`) + `key`, or to nothing when `key` is nil.
    private static func entry(
        _ command: RutaCommand, _ section: HotkeySection, default key: KeyboardShortcuts.Key?,
        plus extra: NSEvent.ModifierFlags = []
    ) -> HotkeyEntry {
        let initial = key.map { KeyboardShortcuts.Shortcut($0, modifiers: controlOption.union(extra)) }
        return HotkeyEntry(
            name: KeyboardShortcuts.Name(command.identifier, initial: initial), title: command.title,
            symbolName: command.symbolName, section: section, action: .command(command))
    }
}
