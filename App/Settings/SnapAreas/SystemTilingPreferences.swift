import Foundation
import RutaCore

/// Reads macOS's own drag-to-tile switches (``SystemTilingSetting``) from
/// the preferences System Settings keeps them in.
///
/// They live in the `com.apple.WindowManager` domain. Ruta isn't sandboxed,
/// so it can read that domain, and the system keeps the values current
/// across processes, so a read straight after the user flips a switch sees
/// it. Ruta never writes the domain: turning macOS's tiling off is the
/// user's call, made in System Settings.
enum SystemTilingPreferences {
    /// System Settings, Desktop & Dock, where the switches are.
    static let desktopAndDockURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")

    private static let domain = "com.apple.WindowManager"

    /// The switches that are on now.
    ///
    /// A switch the user has never touched has no value, and is at its
    /// default, which is on.
    static func enabledSettings() -> Set<SystemTilingSetting> {
        let preferences = UserDefaults(suiteName: domain)
        return Set(
            SystemTilingSetting.allCases.filter { setting in
                preferences?.object(forKey: setting.preferenceKey) as? Bool ?? true
            })
    }
}

extension SystemTilingSetting {
    /// Its label in System Settings, word for word, so the user can find it.
    var systemSettingsLabel: String {
        switch self {
        case .sideEdges: "Drag windows to left or right edge of screen to tile"
        case .menuBar: "Drag windows to menu bar to fill screen"
        }
    }

    /// Its key in the `com.apple.WindowManager` domain.
    fileprivate var preferenceKey: String {
        switch self {
        case .sideEdges: "EnableTilingByEdgeDrag"
        case .menuBar: "EnableTopTilingByEdgeDrag"
        }
    }
}
