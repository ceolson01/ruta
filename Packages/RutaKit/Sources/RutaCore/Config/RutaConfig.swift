import CoreGraphics
import Foundation

/// Everything the user can configure, apart from hotkeys (KeyboardShortcuts
/// stores those) and launch at login (the system's login-item list is the
/// source of truth for that).
///
/// Stored as JSON in `~/Library/Application Support/Ruta/config.json`, so it
/// can be read and edited by hand. Every field has a default, and decoding
/// tolerates missing keys so that a hand-edited or older file still loads.
public struct RutaConfig: Hashable, Sendable, Codable {
    /// The schema version this build writes. Bump it when a change needs a migration.
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var general: GeneralOptions
    public var gaps: GapOptions
    public var grid: GridOptions
    public var snap: SnapOptions
    public var groups: [AppGroup]
    /// Apps Ruta never moves, by bundle identifier.
    public var ignoredBundleIDs: [String]

    public init(
        schemaVersion: Int = RutaConfig.currentSchemaVersion,
        general: GeneralOptions = GeneralOptions(),
        gaps: GapOptions = GapOptions(),
        grid: GridOptions = GridOptions(),
        snap: SnapOptions = SnapOptions(),
        groups: [AppGroup] = [],
        ignoredBundleIDs: [String] = []
    ) {
        self.schemaVersion = schemaVersion
        self.general = general
        self.gaps = gaps
        self.grid = grid
        self.snap = snap
        self.groups = groups
        self.ignoredBundleIDs = ignoredBundleIDs
    }

    public static let `default` = RutaConfig()
}

/// App-wide options.
public struct GeneralOptions: Hashable, Sendable, Codable {
    public var showMenuBarIcon: Bool

    public init(showMenuBarIcon: Bool = true) {
        self.showMenuBarIcon = showMenuBarIcon
    }
}

/// Space between windows, and between windows and the screen edges.
public struct GapOptions: Hashable, Sendable, Codable {
    /// Space between two neighboring windows, in points.
    public var inner: CGFloat
    /// Space between windows and each edge of the visible screen area.
    public var screenEdge: EdgeInsets

    public init(inner: CGFloat = 8, screenEdge: EdgeInsets = EdgeInsets(all: 8)) {
        self.inner = inner
        self.screenEdge = screenEdge
    }

    public static let none = GapOptions(inner: 0, screenEdge: .zero)
}

/// A named set of apps that can be tiled together with one hotkey.
public struct AppGroup: Hashable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    /// The apps in the group. Their order is the order their windows fill the grid.
    public var apps: [AppIdentity]

    public init(id: UUID = UUID(), name: String, apps: [AppIdentity]) {
        self.id = id
        self.name = name
        self.apps = apps
    }
}

/// A persistent reference to an app.
public struct AppIdentity: Hashable, Sendable, Codable {
    public var bundleID: String
    /// Saved for display, so the name still shows when the app isn't running.
    public var name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}
