import Observation
import RutaCore
import os

/// Owns the live ``RutaConfig``: loads it, saves every change, and follows
/// edits made to the file by hand.
///
/// Observable, so Settings views bind to ``config`` and change it through
/// ``update(_:)``, and everything else (the menu bar icon, group hotkeys,
/// each command's planners) reads the current value when it needs it.
///
/// ## A file that can't be read
/// If the file is corrupt at launch, Ruta runs on the defaults in memory and
/// logs why, but leaves the file alone: the user may be halfway through
/// editing it, and overwriting it would throw that work away. Only when the
/// user changes a setting in Ruta is the file replaced, because then the
/// user has chosen Ruta's copy. A missing file is no problem: the store
/// returns the defaults.
///
/// ## Changes before the file has loaded
/// SwiftUI can write a setting before ``start()`` has finished loading: the
/// menu bar icon's binding, or a Settings window opened while Ruta launches.
/// Such a change shows in ``config`` at once and is remembered; once the file
/// has loaded, it's made again on top of what the file holds, and saved. So
/// the file is never overwritten with the defaults in place of the user's
/// groups and settings.
///
/// A remembered change is the closure passed to ``update(_:)``, and it runs
/// again exactly as written. One that names what it changes (sets one value,
/// inserts or removes one item, edits the group with a given ID) lands on the
/// loaded config as the user meant. One that writes a whole collection, or a
/// value worked out from what it saw (every enabled snap zone but one),
/// writes what it saw then: the defaults and the earlier changes, not the
/// file. One that finds items by their position (an `onMove` reorder) may
/// move other items, once the file's are in those places. The window for
/// this is the moment before the file loads, but it's why a change should
/// name what it changes where it can.
///
/// ## Saving
/// Saves happen one at a time, after ``update(_:)`` returns. Each writes the
/// config as it is when the save starts, so changes made while a save is in
/// progress (a slider dragged through twenty values) cost one more save, not
/// twenty. A save is skipped when the file already holds that config.
///
/// A hand edit that arrives while Ruta's own save is being written may end
/// up under that save on disk. So when a save finds that the config changed
/// while it was writing, it saves again: the file always ends up matching
/// ``config``.
///
/// ## Lifecycle
/// Call ``start()`` once at launch. When quitting, call ``finishSaving()``
/// and wait for it, so a change made just before quitting still reaches the
/// disk. ``stop()`` ends the controller without waiting; saves already asked
/// for still happen.
@Observable
public final class ConfigController {
    /// The current config, always validated (``RutaConfig/validated()``).
    /// The defaults until ``start()`` has loaded the file, plus any change
    /// made before then.
    public private(set) var config: RutaConfig = .default

    /// Where the controller is in its life. See "Lifecycle" above.
    private enum Phase {
        /// Created; ``start()`` hasn't been called.
        case idle
        /// ``start()`` is waiting for the store to load the file.
        case loading
        /// Loaded: saving changes and following hand edits.
        case running
        /// ``stop()`` or ``finishSaving()`` was called.
        case stopped
    }

    @ObservationIgnored private let store: any ConfigStoring
    @ObservationIgnored private var phase = Phase.idle
    /// Changes made before the file loaded, in order, to make again on top of
    /// it. See "Changes before the file has loaded" above.
    @ObservationIgnored private var changesBeforeLoad: [(inout RutaConfig) -> Void] = []
    /// Requests to save ``config``. A request carries nothing: the save
    /// writes the config as it is when the request is handled. Keeping only
    /// the newest waiting request merges every change made during a save
    /// into one more save.
    @ObservationIgnored private let saves = SerialQueue<Void>(bufferingPolicy: .bufferingNewest(1))
    /// The config the file is known to hold: what was last loaded, saved, or
    /// adopted from a hand edit. Nil when the file couldn't be loaded, so
    /// any config differs from it.
    @ObservationIgnored private var fileConfig: RutaConfig?
    /// Follows the store's external changes while running.
    @ObservationIgnored private var externalEdits: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger.ruta(.config)

    /// A controller for the config in `store`. Nothing is read until ``start()``.
    public init(store: any ConfigStoring) {
        self.store = store
    }

    /// Ends the external-change task, so a released controller leaves no
    /// task behind.
    isolated deinit {
        externalEdits?.cancel()
    }

    // MARK: Lifecycle

    /// Loads the config, makes any changes from before the load again on top
    /// of it, then starts saving changes and following edits made outside
    /// Ruta. Does nothing after the first call.
    ///
    /// Never fails: see "A file that can't be read" above.
    public func start() async {
        guard phase == .idle else { return }
        phase = .loading
        let loaded = await load()
        // stop() may have been called while the file was loading.
        guard phase == .loading else { return }
        phase = .running
        fileConfig = loaded

        let base = loaded ?? .default
        let replayed = changesBeforeLoad.reduce(base) { config, change in Self.applying(change, to: config) }
        changesBeforeLoad = []
        if replayed != config {
            config = replayed
        }

        saves.start { [weak self] _ in
            await self?.saveConfig()
        }
        // Only a change the user made replaces the file, and only if it
        // changed something: an unreadable file stays as it is otherwise.
        if replayed != base {
            saves.submit(())
        }

        // Subscribed after loading: the store compares each external change
        // with what it last loaded, so it never reports the load itself.
        let changes = store.externalChanges()
        externalEdits = Task { [weak self] in
            for await config in changes {
                // An edit buffered before stop() must not land after it.
                guard !Task.isCancelled else { return }
                self?.adopt(externalChange: config)
            }
        }
    }

    /// Stops following edits made outside Ruta and stops taking saves. A
    /// save already asked for still happens, but this doesn't wait for it:
    /// see ``finishSaving()``. Safe to call more than once.
    public func stop() {
        phase = .stopped
        saves.finish()
        externalEdits?.cancel()
        externalEdits = nil
    }

    /// Stops like ``stop()``, then returns once every change made before it
    /// has been saved. Call it when quitting and wait for it, so a setting
    /// changed just before quitting isn't lost.
    public func finishSaving() async {
        stop()
        await saves.waitUntilDone()
    }

    // MARK: Changing

    /// Changes the config: applies `change` to a copy, validates the result,
    /// publishes it and saves it.
    ///
    /// A change that alters nothing (after validation) is ignored, so nothing
    /// is published or written. Before the file has loaded, `change` is also
    /// kept, to be made again on top of the file (see "Changes before the
    /// file has loaded" above); that's why it's escaping.
    public func update(_ change: @escaping (inout RutaConfig) -> Void) {
        let changed = Self.applying(change, to: config)
        switch phase {
        case .idle, .loading:
            // Kept even when it alters nothing here: setting a value the
            // defaults already have can still change the loaded config.
            changesBeforeLoad.append(change)
            if changed != config {
                config = changed
            }
        case .running, .stopped:
            guard changed != config else { return }
            config = changed
            if !saves.submit(()) {
                logger.notice("Not saving a config change made after stopping")
            }
        }
    }

    // MARK: Loading and saving

    /// The validated config from the store, or nil when it can't be loaded.
    private func load() async -> RutaConfig? {
        do {
            let loaded = try await store.load().validated()
            logger.info("Loaded the config")
            return loaded
        } catch {
            logger.error(
                "Using the default config: the saved one can't be loaded (\(String(describing: error), privacy: .public)). The file is left as it is until a setting changes."
            )
            return nil
        }
    }

    /// Writes ``config`` unless the file already holds it. Runs on the save
    /// queue, one save at a time.
    private func saveConfig() async {
        let saving = config
        guard saving != fileConfig else { return }
        do {
            try await store.save(saving)
            fileConfig = saving
        } catch {
            logger.error("Cannot save the config: \(String(describing: error), privacy: .public)")
        }
        // The config can change while the file is being written. A change
        // made in Ruta has already asked for its own save, but a hand edit
        // adopted meanwhile hasn't, and this save may have landed on top of
        // it. Asking again covers both: waiting requests merge into one, and
        // the next save is skipped if the file already holds the config.
        if config != saving {
            saves.submit(())
        }
    }

    /// Replaces the config with one edited outside Ruta. Not saved: it came
    /// from the file.
    private func adopt(externalChange: RutaConfig) {
        let changed = externalChange.validated()
        fileConfig = changed
        guard changed != config else { return }
        config = changed
        logger.info("Reloaded the config after an external edit")
    }

    /// `config` with `change` made to it, validated, the way ``update(_:)``
    /// makes every change.
    private static func applying(_ change: (inout RutaConfig) -> Void, to config: RutaConfig) -> RutaConfig {
        var changed = config
        change(&changed)
        return changed.validated()
    }
}
