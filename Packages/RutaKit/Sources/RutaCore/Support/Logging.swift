import Foundation
import os

/// Log categories, so `log stream` can filter by area.
///
///     log stream --predicate 'subsystem == "com.curtisolson.Ruta.dev" && category == "ax"'
public enum LogCategory: String, Sendable, CaseIterable {
    case app
    case ax
    case events
    case layout
    case hotkeys
    case config
    /// The mouse watching behind drag-to-snap.
    case input
    /// Opening at login.
    case loginItem
    /// Checking for updates and installing them.
    case updates
}

extension Logger {
    /// The app's bundle identifier, so Debug and Release builds log separately.
    public static let rutaSubsystem: String = Bundle.main.bundleIdentifier ?? "com.curtisolson.Ruta"

    /// A logger for one area of Ruta.
    public static func ruta(_ category: LogCategory) -> Logger {
        Logger(subsystem: rutaSubsystem, category: category.rawValue)
    }
}
