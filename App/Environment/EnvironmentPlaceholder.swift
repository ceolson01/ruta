import Foundation
import RutaCore
import os

/// What a view gets when it reads one of Ruta's environment values that
/// `rutaEnvironment(_:)` never injected, and the alarm that goes with it.
///
/// Previews rely on the defaults: sample state, with changes kept in memory.
/// In the running app, reaching a default means a view outside every
/// injected scene (SwiftUI hosted in an AppKit panel, say) read the value.
/// It would show the default config or no marks, and its changes would go
/// nowhere, all without an error. That's a wiring bug, so outside previews
/// it's logged as a fault, which Console shows and keeps.
///
/// A fault rather than a crash in Debug builds: the view still works on
/// sample state, and a crash would take every hotkey down with it.
enum EnvironmentPlaceholder {
    /// Whether this process renders Xcode previews, where the defaults are
    /// expected.
    private static let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

    /// The values reported so far, so each is logged once rather than on
    /// every view update.
    private static var reported: Set<String> = []

    /// `placeholder`, after reporting that `name` was read without being
    /// injected.
    static func value<Value>(_ placeholder: Value, for name: String) -> Value {
        reportMissing(name)
        return placeholder
    }

    /// Reports that the environment value `name` was used without being
    /// injected, unless this is a preview or it was reported already.
    static func reportMissing(_ name: String) {
        guard !isPreview, reported.insert(name).inserted else { return }
        Logger.ruta(.app).fault(
            "\(name, privacy: .public) was read from the environment without rutaEnvironment(_:): using a placeholder")
    }
}
