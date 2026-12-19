import Foundation
import RutaCore
import os

/// Reports an environment action (`performCommand`, `showAppPicker`,
/// `dumpWindows`) that was called without `rutaEnvironment(_:)` having
/// injected it, so a button that silently does nothing is easy to trace.
///
/// It reports calls, not reads: SwiftUI reads a key's default whenever it
/// writes the real value through the key path, so a report on read would
/// fire for every correct injection. A fault rather than a crash: the rest
/// of the app, every hotkey included, keeps working.
enum MissingEnvironmentAction {
    /// Whether this process renders Xcode previews, where actions are often
    /// left out on purpose.
    private static let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

    /// The values reported so far, so each is logged once rather than on
    /// every view update.
    private static var reported: Set<String> = []

    /// Reports that the environment action `name` was called without being
    /// injected, unless this is a preview or it was reported already.
    static func reportMissing(_ name: String) {
        guard !isPreview, reported.insert(name).inserted else { return }
        Logger.ruta(.app).fault(
            "\(name, privacy: .public) was called without rutaEnvironment(_:) injecting it")
    }
}
