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

    /// The schema version of the file this came from, after migration: always
    /// ``currentSchemaVersion`` once ``ConfigCodec`` has decoded it.
    public var schemaVersion: Int
    /// App-wide options.
    public var general: GeneralOptions
    /// Space between windows, and between windows and the screen edges.
    public var gaps: GapOptions
    /// How the smart grid chooses and fills its shape.
    public var grid: GridOptions
    /// How snapping a single window behaves.
    public var snap: SnapOptions
    /// Saved app groups, each tiled together with one hotkey.
    public var groups: [AppGroup]
    /// Apps Ruta never moves, by bundle identifier.
    public var ignoredBundleIDs: [String]

    /// A config with the defaults for anything not given. Any values are
    /// accepted here; ``validated()`` forces them into range.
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

    /// The config a fresh install uses, and the one used when there's no
    /// config file yet.
    public static let `default` = RutaConfig()
}

/// App-wide options.
public struct GeneralOptions: Hashable, Sendable, Codable {
    /// Whether Ruta shows its icon in the menu bar.
    public var showMenuBarIcon: Bool

    /// App-wide options; the menu bar icon shows by default.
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

    /// No gaps by default: windows sit flush against each other and the
    /// screen edges, so tiling wastes none of the screen. Settings > General
    /// adds space between windows and at the edges for anyone who wants it.
    ///
    /// A config file that leaves out `gaps`, or either key in it, gets these
    /// defaults, so a hand-written file without gaps tiles flush too. Files
    /// Ruta saved keep their gaps: it always writes both keys.
    ///
    /// Any values are accepted here; ``validated()`` forces them into range.
    public init(inner: CGFloat = 0, screenEdge: EdgeInsets = .zero) {
        self.inner = inner
        self.screenEdge = screenEdge
    }

    /// No gaps at all: windows touch each other and the screen edges. The
    /// same as the defaults today, but it says "no gaps" on purpose, so code
    /// and tests that need none keep meaning it if the defaults change.
    public static let none = GapOptions(inner: 0, screenEdge: .zero)
}

/// A named set of apps that can be tiled together with one hotkey.
public struct AppGroup: Hashable, Sendable, Codable, Identifiable {
    /// A stable identity. Commands refer to a group by it (see
    /// ``TileScope/group(_:)``), so renaming the group breaks nothing.
    public var id: UUID
    /// The name shown in menus and settings.
    public var name: String
    /// The apps in the group. Their order is the order their windows fill the grid.
    public var apps: [AppIdentity]

    /// A group with a fresh `id` unless one is given.
    public init(id: UUID = UUID(), name: String, apps: [AppIdentity]) {
        self.id = id
        self.name = name
        self.apps = apps
    }
}

/// A persistent reference to an app.
public struct AppIdentity: Hashable, Sendable, Codable {
    /// The app's bundle identifier, such as `com.apple.Terminal`: what
    /// matches the app's windows, since names can be localized or change.
    public var bundleID: String
    /// Saved for display, so the name still shows when the app isn't running.
    public var name: String

    /// A reference to the app with `bundleID`, shown as `name`.
    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}
