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
/// and go. Which groups get which name and default, and when a stored
/// shortcut may be erased, is decided by `GroupShortcutNames` (tested in
/// RutaFeatures); this type only makes the KeyboardShortcuts calls. In short:
/// a group created while Ruta runs gets Ctrl+Opt+<its position> if it's one
/// of the first nine and nothing else uses that combination, groups that
/// existed at launch keep whatever is stored for them, and a group's stored
/// shortcut is erased only by ``deleteGroup(_:)``. A group that merely
/// vanishes from the config (a hand edit with a typo, say) loses its entry,
/// so its hotkey stops firing, but keeps its shortcut for when it's back.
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
    @ObservationIgnored private var groupShortcuts = GroupShortcutNames<KeyboardShortcuts.Name>()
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

    /// Deletes the group with `id` from the config and erases its stored
    /// shortcut, so its key combination is free again and UserDefaults
    /// doesn't collect names that mean nothing.
    ///
    /// The Groups settings tab deletes groups through this, never by editing
    /// the config directly: a group that disappears from the config any
    /// other way keeps its shortcut, in case it comes back.
    func deleteGroup(_ id: AppGroup.ID) {
        configuration.update { $0.groups.removeAll { $0.id == id } }
        guard let name = groupShortcuts.delete(id) else { return }
        // Clear through the very name the listener registered. KeyboardShortcuts
        // unregisters the system hotkey only when no *other* name still uses
        // the combination, and names with different defaults are different
        // names: clearing through a copy without the default (as
        // `storedNames` returns) would leave the hotkey registered for good.
        KeyboardShortcuts.setShortcut(nil, for: name)
        // A name with a default stores "disabled" when cleared, rather than
        // removing its key. A copy without the default removes the key, as
        // KeyboardShortcuts documents for cleaning up `storedNames`.
        for stored in KeyboardShortcuts.storedNames where stored.rawValue == name.rawValue {
            KeyboardShortcuts.setShortcut(nil, for: stored)
        }
    }

    /// Rebuilds the group entries for `groups`, in order, with each group's
    /// name from ``groupShortcuts``.
    private func update(for groups: [AppGroup]) {
        // Every combination stored before this update: the built-in entries'
        // and every group's, including groups missing from the config.
        let knownNames = Self.standardEntries.map(\.name) + groupShortcuts.allNames
        let names = groupShortcuts.names(for: groups.map(\.id)) { id, digit in
            let identifier = "\(RutaCommand.tile(.group(id)).identifier)-\(id.uuidString)"
            return KeyboardShortcuts.Name(identifier, initial: digit.flatMap(Self.digitShortcut))
        } isDigitTaken: { digit in
            guard let shortcut = Self.digitShortcut(digit) else { return true }
            return knownNames.contains { KeyboardShortcuts.getShortcut(for: $0) == shortcut }
        }

        let entries = zip(groups, names).map { group, name in
            HotkeyEntry(
                name: name, title: group.name.isEmpty ? "Untitled Group" : group.name,
                symbolName: TileScope.group(group.id).symbolName, section: .groups,
                action: .command(.tile(.group(group.id))))
        }
        if entries != groupEntries {
            groupEntries = entries
        }
    }

    /// Ctrl+Opt+`digit`, the default a new group may be offered, or nil for
    /// a digit without a key (anything outside 1–9).
    private static func digitShortcut(_ digit: Int) -> KeyboardShortcuts.Shortcut? {
        guard digitKeys.indices.contains(digit - 1) else { return nil }
        return KeyboardShortcuts.Shortcut(digitKeys[digit - 1], modifiers: controlOption)
    }

    // MARK: Built-in entries

    /// The modifiers every default uses.
    private static let controlOption: NSEvent.ModifierFlags = [.control, .option]

    /// The keys for the digits 1–9, in order, which groups default to with
    /// ``controlOption``. One per `GroupShortcutNames.defaultDigits`.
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
