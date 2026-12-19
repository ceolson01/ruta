import Foundation

/// The tabs of the Settings window.
///
/// The raw value is what `@AppStorage` persists, so don't rename cases once
/// they ship.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case shortcuts
    case tiling
    case groups
    case snapAreas
    case about

    /// The `@AppStorage` key that remembers the selected tab.
    static let storageKey = "settings.selectedTab"

    /// `Identifiable` conformance: each case is its own identity.
    var id: Self { self }

    /// The tab's label.
    var title: String {
        switch self {
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .tiling: "Tiling"
        case .groups: "Groups"
        case .snapAreas: "Snap Areas"
        case .about: "About"
        }
    }

    /// The SF Symbol shown on the tab.
    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "command"
        case .tiling: "square.grid.2x2"
        case .groups: "square.stack"
        case .snapAreas: "rectangle.dashed"
        case .about: "info.circle"
        }
    }
}
