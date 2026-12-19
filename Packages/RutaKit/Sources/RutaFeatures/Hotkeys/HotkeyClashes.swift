/// The rule that no two of Ruta's hotkeys share a key combination.
///
/// KeyboardShortcuts registers one system hotkey per combination and, when
/// it's pressed, runs every name that stores it. Two Ruta hotkeys on one
/// combination would both run, in no fixed order: tiling a group and then
/// undoing that very tile, say. KeyboardShortcuts' recorder refuses
/// combinations the system or the main menu use, but knows nothing of the
/// app's other names, so the app's `HotkeyCatalog` asks this instead:
/// - before a recorder stores a combination (``hotkey(using:except:)``),
/// - before a new group is offered a default (the same question), and
/// - before Restore Defaults puts the built-in combinations back
///   (``hotkeysClashing(afterRestoring:)``).
///
/// A snapshot: every hotkey with the combination it has when the question is
/// asked. KeyboardShortcuts stores the combinations, in UserDefaults, and any
/// recorder can change them, so the catalog reads them fresh for each
/// question rather than keeping a copy up to date.
///
/// Generic over `Hotkey` and `Shortcut` so the rule needs no
/// KeyboardShortcuts and is tested with plain values; the app uses its
/// `HotkeyEntry` and `KeyboardShortcuts.Shortcut`. Hotkeys are told apart by
/// `id`, which stays the same when a group is renamed.
public struct HotkeyClashes<Hotkey: Identifiable, Shortcut: Hashable> {
    /// Every hotkey with its combination, or nil when it has none, in the
    /// order a clash names them.
    private let assignments: [(hotkey: Hotkey, shortcut: Shortcut?)]

    /// A snapshot of `assignments`: each hotkey with the combination it has
    /// now, or nil for none.
    public init(_ assignments: [(hotkey: Hotkey, shortcut: Shortcut?)]) {
        self.assignments = assignments
    }

    /// The hotkey that already uses `shortcut`, or nil when it's free.
    ///
    /// - Parameter recording: The hotkey `shortcut` is meant for, which is
    ///   left out: recording a hotkey's own combination again is no clash.
    ///   Nil when the combination isn't for any hotkey yet.
    public func hotkey(using shortcut: Shortcut, except recording: Hotkey.ID? = nil) -> Hotkey? {
        assignments.first { $0.hotkey.id != recording && $0.shortcut == shortcut }?.hotkey
    }

    /// The hotkeys to clear before putting some hotkeys back to their
    /// defaults: every other hotkey whose combination one of those defaults
    /// would take.
    ///
    /// - Parameter defaults: Each restored hotkey's id and its default
    ///   combination, or nil for one without a default. Restored hotkeys are
    ///   never in the result, whatever they use now: they're about to change.
    /// - Returns: The clashing hotkeys, in snapshot order.
    public func hotkeysClashing(afterRestoring defaults: [(id: Hotkey.ID, shortcut: Shortcut?)]) -> [Hotkey] {
        let restored = Set(defaults.map(\.id))
        let restoredShortcuts = Set(defaults.compactMap(\.shortcut))
        return assignments.compactMap { assignment in
            guard !restored.contains(assignment.hotkey.id),
                let shortcut = assignment.shortcut, restoredShortcuts.contains(shortcut)
            else { return nil }
            return assignment.hotkey
        }
    }
}
