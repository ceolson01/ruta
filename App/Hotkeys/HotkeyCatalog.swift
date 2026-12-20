import AppKit
import KeyboardShortcuts
import Observation
import RutaCore
import RutaFeatures
import os

private let logger = Logger.ruta(.hotkeys)

/// Every hotkey Ruta offers: one per action, plus one per saved group.
///
/// The menu and the Shortcuts tab list actions in ``ActionSection``'s order
/// and look each one's entry up by action (``entry(for:)``): the menu shows
/// the shortcut beside the item, Settings a recorder for it. The Groups
/// submenu and the Groups tab do the same for each group.
/// ``HotkeyListener`` listens to every entry's key combination.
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
///
/// ## One combination, one hotkey
/// KeyboardShortcuts runs every name that stores the pressed combination, so
/// two entries sharing one would both run. The catalog keeps them apart with
/// the tested `HotkeyClashes` rule, over every entry including those of
/// groups missing from the config (their shortcuts are only waiting):
/// recorders refuse a combination in use (``entry(using:except:)``), a new
/// group is offered a default only when it's free, and
/// ``restoreDefaults()`` first clears any group shortcut a default would
/// take back.
///
/// Every shortcut the catalog erases is logged (info, category `hotkeys`),
/// so a group hotkey that stops working can be traced to a deletion or to
/// Restore Defaults.
@Observable
final class HotkeyCatalog {
    /// Every entry: the built-in ones, then one per group in the config's order.
    var entries: [HotkeyEntry] { Self.standardEntries + groupEntries }

    /// One entry per saved group, in the config's order.
    private(set) var groupEntries: [HotkeyEntry] = []

    /// The latest entry of every group seen this launch and not deleted: the
    /// current groups', and those of groups missing from the config right
    /// now, which keep their stored shortcuts for when they come back. A
    /// combination any of them stores is taken.
    @ObservationIgnored private var entryByGroup: [AppGroup.ID: HotkeyEntry] = [:]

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

    /// The entry that performs `action`, for the menu and Settings, which
    /// show its shortcut or a recorder for it. Nil when there's none, as for
    /// a group the catalog hasn't caught up with yet.
    func entry(for action: UserAction) -> HotkeyEntry? {
        entries.first { $0.action == action }
    }

    // MARK: Clashes

    /// The entry, other than the one named `name`, whose stored shortcut is
    /// already `shortcut`, or nil when the combination is free.
    ///
    /// Includes the entries of groups missing from the config right now, so
    /// a combination waiting for a group to come back isn't handed out. A
    /// recorder asks this before storing what the user pressed.
    func entry(using shortcut: KeyboardShortcuts.Shortcut, except name: KeyboardShortcuts.Name) -> HotkeyEntry? {
        clashes().hotkey(using: shortcut, except: name.rawValue)
    }

    /// The group entries that ``restoreDefaults()`` would clear: those whose
    /// stored shortcut is one of the built-in defaults.
    func entriesClearedByRestoringDefaults() -> [HotkeyEntry] {
        clashes().hotkeysClashing(afterRestoring: Self.standardEntries.map { ($0.id, $0.name.initialShortcut) })
    }

    /// Puts every built-in hotkey back to its default, after clearing each
    /// group shortcut a default would clash with
    /// (``entriesClearedByRestoringDefaults()``).
    ///
    /// The groups go first, so no two names ever share a combination. Each
    /// is cleared through its own name, the very one the listener registered
    /// (see ``deleteGroup(_:)`` for why that matters). `reset` (not
    /// `resetAll`, which clears to nothing) applies each built-in name's
    /// initial shortcut.
    func restoreDefaults() {
        for entry in entriesClearedByRestoringDefaults() {
            let keys = entry.name.loggedKeys
            KeyboardShortcuts.setShortcut(nil, for: entry.name)
            logger.info(
                """
                Restore Defaults erased the shortcut of group \(entry.title, privacy: .private): \
                \(entry.name.rawValue, privacy: .public) (\(keys, privacy: .public)), which a default takes back
                """)
        }
        KeyboardShortcuts.reset(Self.standardEntries.map(\.name))
        logger.info("Restored the default shortcuts")
    }

    /// The clash rule over every entry that holds a combination, each with
    /// its stored shortcut as it is now: the built-in entries, the current
    /// groups' in the config's order, then those of groups missing from the
    /// config, by title.
    private func clashes() -> HotkeyClashes<HotkeyEntry, KeyboardShortcuts.Shortcut> {
        let current = Set(groupEntries.map(\.id))
        let missing = entryByGroup.values
            .filter { !current.contains($0.id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let known = entries + missing
        return HotkeyClashes(known.map { ($0, KeyboardShortcuts.getShortcut(for: $0.name)) })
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
        // Gone from the catalog now; its title names the group in the log below.
        let entry = entryByGroup.removeValue(forKey: id)
        guard let name = groupShortcuts.delete(id) else { return }
        let keys = name.loggedKeys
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
        logger.info(
            """
            Erased the shortcut of deleted group \(entry?.title ?? "", privacy: .private): \
            \(name.rawValue, privacy: .public) (\(keys, privacy: .public))
            """)
    }

    /// Rebuilds the group entries for `groups`, in order, with each group's
    /// name from ``groupShortcuts``.
    private func update(for groups: [AppGroup]) {
        let names = groupShortcuts.names(for: groups.map(\.id)) { id, digit in
            let identifier = "\(RutaCommand.tile(.group(id)).identifier)-\(id.uuidString)"
            return KeyboardShortcuts.Name(identifier, initial: digit.flatMap(Self.digitShortcut))
        } isDigitTaken: { digit in
            // Asked only for a new group, so the stored shortcuts are read
            // only then, not on every keystroke in a group's name field.
            guard let shortcut = Self.digitShortcut(digit) else { return true }
            return clashes().hotkey(using: shortcut) != nil
        }

        let entries = zip(groups, names).map { group, name in
            HotkeyEntry(name: name, title: group.displayName, action: .command(.tile(.group(group.id))))
        }
        for (group, entry) in zip(groups, entries) {
            entryByGroup[group.id] = entry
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

    /// One entry per built-in action, with its default.
    ///
    /// The order decides nothing on screen: the menu and the Shortcuts tab
    /// follow ``ActionSection``. It groups the defaults so they're easy to
    /// scan.
    static let standardEntries: [HotkeyEntry] = [
        entry(.snap(.leftHalf), default: .leftArrow),
        entry(.snap(.rightHalf), default: .rightArrow),
        entry(.snap(.topHalf), default: .upArrow),
        entry(.snap(.bottomHalf), default: .downArrow),

        entry(.snap(.topLeft), default: .u),
        entry(.snap(.topRight), default: .i),
        entry(.snap(.bottomLeft), default: .j),
        entry(.snap(.bottomRight), default: .k),

        entry(.snap(.firstThird), default: .d),
        entry(.snap(.centerThird), default: .f),
        entry(.snap(.lastThird), default: .g),
        entry(.snap(.firstTwoThirds), default: .e),
        entry(.snap(.lastTwoThirds), default: .t),

        entry(.snap(.maximize), default: .return),
        entry(.snap(.center), default: .c),
        entry(.snap(.smaller), default: .minus),
        entry(.snap(.larger), default: .equal),
        entry(.restore, default: .delete),

        entry(.snap(.previousDisplay), default: .leftArrow, plus: .command),
        entry(.snap(.nextDisplay), default: .rightArrow, plus: .command),

        entry(.tile(.frontmostApp), default: .a),
        entry(.tile(.allVisible), default: .w),
        // Not a command, so it has no command identifier to be named by.
        entry(.toggleAppPicker, named: "pick-apps", default: .p),
        entry(.toggleMark, default: .m),
        entry(.tile(.marked), default: .m, plus: .shift),
        entry(.clearMarks, default: nil),
        entry(.undoLayout, default: .z),
    ]

    /// An entry for `command`, named by the command's identifier.
    private static func entry(
        _ command: RutaCommand, default key: KeyboardShortcuts.Key?, plus extra: NSEvent.ModifierFlags = []
    ) -> HotkeyEntry {
        entry(.command(command), named: command.identifier, default: key, plus: extra)
    }

    /// An entry for `action`, stored under `name`, defaulting to Ctrl+Opt
    /// (plus `extra`) + `key`, or to nothing when `key` is nil.
    ///
    /// The title is the action's own, the one the menu shows, so a rename
    /// in `Presentation.swift` reaches the menu, the Shortcuts tab and the
    /// clash alert together.
    private static func entry(
        _ action: UserAction, named name: String, default key: KeyboardShortcuts.Key?,
        plus extra: NSEvent.ModifierFlags = []
    ) -> HotkeyEntry {
        let initial = key.map { KeyboardShortcuts.Shortcut($0, modifiers: controlOption.union(extra)) }
        return HotkeyEntry(
            name: KeyboardShortcuts.Name(name, initial: initial), title: action.title, action: action)
    }
}
