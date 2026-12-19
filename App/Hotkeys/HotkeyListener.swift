import KeyboardShortcuts
import Observation
import RutaCore

/// Listens to every hotkey in a ``HotkeyCatalog`` and performs its action
/// when the key combination goes down.
///
/// Each entry gets one task that consumes `KeyboardShortcuts.events(.keyDown,
/// for:)`. KeyboardShortcuts registers the system hotkey while such a stream
/// is being consumed and unregisters it when the stream ends, so cancelling a
/// task is how an entry's hotkey goes away. The listener observes the
/// catalog's entries and adds or cancels tasks as groups come and go.
///
/// That unregistering only works while the entry's combination is still
/// stored when the stream ends: KeyboardShortcuts looks the combination up
/// to find the hotkey. Anything that erases a stored shortcut must do so
/// through the entry's own name, as ``HotkeyCatalog/deleteGroup(_:)``
/// explains, or the hotkey stays registered.
///
/// Firing on key down (rather than key up) makes a snap feel immediate.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when quitting; both are
/// idempotent.
final class HotkeyListener {
    private let catalog: HotkeyCatalog
    private let perform: @MainActor (HotkeyAction) -> Void
    /// One key-down task per entry name.
    private var listeners: [KeyboardShortcuts.Name: Task<Void, Never>] = [:]
    /// Follows the catalog's entries while started.
    private var entryUpdates: Task<Void, Never>?

    /// A listener for `catalog`'s entries that hands each pressed entry's
    /// action to `perform`.
    init(catalog: HotkeyCatalog, perform: @escaping @MainActor (HotkeyAction) -> Void) {
        self.catalog = catalog
        self.perform = perform
    }

    /// Stops listening, so a released listener leaves no hotkey registered.
    isolated deinit {
        stop()
    }

    /// Starts listening to every entry, now and as the catalog changes.
    /// Does nothing if already started.
    func start() {
        guard entryUpdates == nil else { return }
        let catalog = catalog
        entryUpdates = Task { [weak self] in
            // Observations yields the current entries first, then every change.
            for await entries in Observations({ catalog.entries }) {
                guard !Task.isCancelled else { return }
                self?.listen(to: entries)
            }
        }
    }

    /// Stops listening to every hotkey, which unregisters them.
    func stop() {
        entryUpdates?.cancel()
        entryUpdates = nil
        for listener in listeners.values {
            listener.cancel()
        }
        listeners = [:]
    }

    /// Listens to exactly `entries`: keeps existing listeners, starts new
    /// ones, and cancels those whose entry is gone.
    private func listen(to entries: [HotkeyEntry]) {
        let wanted = Set(entries.map(\.name))
        for (name, listener) in listeners where !wanted.contains(name) {
            listener.cancel()
            listeners[name] = nil
        }
        for entry in entries where listeners[entry.name] == nil {
            let perform = perform
            let action = entry.action
            listeners[entry.name] = Task {
                for await _ in KeyboardShortcuts.events(.keyDown, for: entry.name) {
                    perform(action)
                }
            }
        }
    }
}
