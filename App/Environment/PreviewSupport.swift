import RutaCore
import RutaFeatures

// Stand-ins for the system, so previews and the environment's defaults can
// create the real use-case types without touching Accessibility, the config
// file or the event monitors. Nothing here should be used in the running
// app: `AppEnvironment` injects the real instances into every scene, and
// `EnvironmentPlaceholder` logs a fault if a view reads a default anyway.

extension ConfigController {
    /// The environment's default: the default config, kept in memory.
    static let placeholder = preview()

    /// A controller holding `config`, for previews. Changes stay in memory.
    static func preview(_ config: RutaConfig = .default) -> ConfigController {
        let controller = ConfigController(store: PreviewConfigStore())
        controller.update { $0 = config }
        return controller
    }
}

extension MarkedWindows {
    /// The environment's default: nothing marked.
    static let placeholder = preview()

    /// Marks with `ids` marked, in that order, for previews.
    static func preview(_ ids: [WindowID] = []) -> MarkedWindows {
        let marks = MarkedWindows(events: PreviewEventSource())
        for id in ids {
            marks.toggle(id)
        }
        return marks
    }
}

extension AccessibilityStatus {
    /// The environment's default: access for every app.
    static let placeholder = preview()

    /// A status fixed at `access`, for previews.
    static func preview(_ access: AccessibilityAccess = .allApps) -> AccessibilityStatus {
        AccessibilityStatus(permissions: PreviewPermissions(access: access))
    }
}

extension HotkeyCatalog {
    /// The environment's default: the built-in hotkeys and no groups.
    static let placeholder = preview()

    /// A catalog over `configuration`, for previews. It's never started, so
    /// it lists only the built-in hotkeys, but deleting a group through it
    /// (``deleteGroup(_:)``) changes `configuration`: inject the same
    /// controller as `\.configController` so a preview sees the change.
    static func preview(_ configuration: ConfigController = .placeholder) -> HotkeyCatalog {
        HotkeyCatalog(configuration: configuration)
    }
}

/// A config store without a file: loads the defaults, forgets every save,
/// and never changes on its own.
private nonisolated struct PreviewConfigStore: ConfigStoring {
    func load() async throws -> RutaConfig { .default }
    func save(_ config: RutaConfig) async throws {}
    func externalChanges() -> AsyncStream<RutaConfig> { AsyncStream { $0.finish() } }
}

/// An event source where nothing ever happens.
private nonisolated struct PreviewEventSource: SystemEventSource {
    func events() -> AsyncStream<SystemEvent> { AsyncStream { $0.finish() } }
}

/// Accessibility access fixed at one level.
private nonisolated struct PreviewPermissions: AccessibilityAuthorizing {
    let access: AccessibilityAccess

    func accessChanges() -> AsyncStream<AccessibilityAccess> {
        AsyncStream { continuation in
            continuation.yield(access)
            continuation.finish()
        }
    }

    func requestAccess() {}
}
