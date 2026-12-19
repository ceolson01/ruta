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
/// ## Lifecycle
/// Call ``start()`` once at launch, before showing UI that changes settings,
/// and ``stop()`` when quitting. Saves happen in order, one at a time, after
/// ``update(_:)`` returns; a save still in progress at ``stop()`` isn't
/// waited for.
@Observable
public final class ConfigController {
    /// The current config, always validated (``RutaConfig/validated()``).
    /// The defaults until ``start()`` has loaded the file.
    public private(set) var config: RutaConfig = .default

    @ObservationIgnored private let store: any ConfigStoring
    /// Saves configs one at a time, in order. Only the newest waiting config
    /// matters, so a slider dragged through twenty values while a save is in
    /// progress costs one more save, not twenty.
    @ObservationIgnored private let saves = SerialQueue<RutaConfig>(bufferingPolicy: .bufferingNewest(1))
    /// Follows the store's external changes while started.
    @ObservationIgnored private var externalEdits: Task<Void, Never>?
    @ObservationIgnored private var isStarted = false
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

    /// Loads the config, then starts saving changes and following edits made
    /// outside Ruta. Does nothing after the first call.
    ///
    /// Never fails: see "A file that can't be read" above.
    public func start() async {
        guard !isStarted else { return }
        isStarted = true
        do {
            config = try await store.load().validated()
            logger.info("Loaded the config")
        } catch {
            logger.error(
                "Using the default config: the saved one can't be loaded (\(String(describing: error), privacy: .public)). The file is left as it is until a setting changes."
            )
        }

        let store = store
        let logger = logger
        saves.start { config in
            do {
                try await store.save(config)
            } catch {
                logger.error("Cannot save the config: \(String(describing: error), privacy: .public)")
            }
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

    /// Stops saving and following external edits.
    public func stop() {
        saves.stop()
        externalEdits?.cancel()
        externalEdits = nil
    }

    /// Changes the config: applies `transform` to a copy, validates the
    /// result, publishes it and saves it.
    ///
    /// A transform that changes nothing (after validation) is ignored, so
    /// nothing is published or written.
    public func update(_ transform: (inout RutaConfig) -> Void) {
        var changed = config
        transform(&changed)
        changed = changed.validated()
        guard changed != config else { return }
        config = changed
        saves.submit(changed)
    }

    /// Replaces the config with one edited outside Ruta. Not saved: it came
    /// from the file.
    private func adopt(externalChange: RutaConfig) {
        let changed = externalChange.validated()
        guard changed != config else { return }
        config = changed
        logger.info("Reloaded the config after an external edit")
    }
}
