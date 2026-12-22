import Foundation
import RutaCore
import RutaFeatures
import SwiftUI

// Stand-ins for the system, so previews can create the real use-case types
// without touching Accessibility, the config file or the event monitors.
// Nothing here is used in the running app: `AppEnvironment` injects the real
// instances into every scene.

extension View {
    /// Injects preview instances of every model views read, so a preview
    /// never stops for a model it forgot. Pass only what the preview is about.
    ///
    /// The config and the hotkey catalog share one controller, as in the app:
    /// deleting a group through the catalog changes the config the view shows.
    ///
    /// - Parameters:
    ///   - config: The config to show. Changes stay in memory.
    ///   - marked: The marked windows, in mark order.
    ///   - access: The Accessibility access level.
    func previewEnvironment(
        config: RutaConfig = .default,
        marked: [WindowID] = [],
        access: AccessibilityAccess = .allApps
    ) -> some View {
        let configuration = ConfigController.preview(config)
        return
            self
            .environment(configuration)
            .environment(HotkeyCatalog(configuration: configuration))
            .environment(MarkedWindows.preview(marked))
            .environment(AccessibilityStatus.preview(access))
            .environment(LaunchAtLogin.preview())
            .environment(SoftwareUpdate.preview())
    }
}

extension ConfigController {
    /// A controller holding `config`, for previews. Changes stay in memory.
    static func preview(_ config: RutaConfig = .default) -> ConfigController {
        let controller = ConfigController(store: PreviewConfigStore())
        controller.update { $0 = config }
        return controller
    }
}

extension MarkedWindows {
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
    /// A status fixed at `access`, for previews.
    static func preview(_ access: AccessibilityAccess = .allApps) -> AccessibilityStatus {
        AccessibilityStatus(permissions: PreviewPermissions(access: access))
    }
}

extension SoftwareUpdate {
    /// Updates that always find a newer version, for previews. Nothing goes
    /// online, and installing it changes nothing.
    static func preview() -> SoftwareUpdate {
        SoftwareUpdate(
            currentVersion: AppVersion(0, 0, 0), releases: PreviewUpdates(), installer: PreviewUpdates(), relaunch: {})
    }
}

/// A made-up release, always there and never installed.
nonisolated struct PreviewUpdates: ReleaseProviding, UpdateInstalling {
    /// The release previews show.
    static let release = AppRelease(
        version: AppVersion(1, 2, 0), archiveURL: URL(filePath: "/dev/null"), notesURL: URL(filePath: "/dev/null"))

    func latestRelease() async throws(UpdateError) -> AppRelease { Self.release }
    func install(_ release: AppRelease) async throws(UpdateError) {}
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

    /// Nothing changes in a preview, so nothing is missed.
    func settingsChangesThatMissedRuta() -> AsyncStream<AccessibilityAccess> {
        AsyncStream { $0.finish() }
    }

    func requestAccess() {}
}
