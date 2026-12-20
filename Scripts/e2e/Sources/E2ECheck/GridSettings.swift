import Foundation

/// The Tiling settings the expected layouts depend on.
///
/// ``ExpectedLayout`` and the scenarios assume Ruta's defaults: six windows
/// make a 2×3 grid, a second press changes the shape, five windows give the
/// focused one the larger slot. Change Settings > Tiling and those sums stop
/// holding, so a run would fail in a way that looks like a Ruta bug. The
/// harness reads these settings first and refuses to run when they aren't the
/// defaults, rather than guessing.
///
/// Gaps aren't here: ``Gaps`` reads them, and the checks use them directly.
public struct GridSettings: Equatable, Sendable {
    public var unevenStrategy: String
    public var maxRows: Int
    public var maxColumns: Int
    public var preferredCellAspect: Double
    public var emptyCellPenalty: Double
    public var ordering: String
    public var cycleOnRepeat: Bool

    /// The app's defaults (`GridOptions` in RutaCore).
    public static let `default` = GridSettings(
        unevenStrategy: "focused-larger", maxRows: 3, maxColumns: 4, preferredCellAspect: 1.4,
        emptyCellPenalty: 0.35, ordering: "focused-first", cycleOnRepeat: true)

    public init(
        unevenStrategy: String, maxRows: Int, maxColumns: Int, preferredCellAspect: Double,
        emptyCellPenalty: Double, ordering: String, cycleOnRepeat: Bool
    ) {
        self.unevenStrategy = unevenStrategy
        self.maxRows = maxRows
        self.maxColumns = maxColumns
        self.preferredCellAspect = preferredCellAspect
        self.emptyCellPenalty = emptyCellPenalty
        self.ordering = ordering
        self.cycleOnRepeat = cycleOnRepeat
    }

    /// Reads the settings from config file contents. Like the app, it takes
    /// the default for a key that's missing or isn't the right kind of value.
    public init(configData: Data) {
        let root = try? JSONSerialization.jsonObject(with: configData) as? [String: Any]
        let grid = root?["grid"] as? [String: Any]
        let defaults = GridSettings.default
        self.init(
            unevenStrategy: grid?["unevenStrategy"] as? String ?? defaults.unevenStrategy,
            maxRows: grid?["maxRows"] as? Int ?? defaults.maxRows,
            maxColumns: grid?["maxColumns"] as? Int ?? defaults.maxColumns,
            preferredCellAspect: grid?["preferredCellAspect"] as? Double ?? defaults.preferredCellAspect,
            emptyCellPenalty: grid?["emptyCellPenalty"] as? Double ?? defaults.emptyCellPenalty,
            ordering: grid?["ordering"] as? String ?? defaults.ordering,
            cycleOnRepeat: grid?["cycleOnRepeat"] as? Bool ?? defaults.cycleOnRepeat)
    }

    /// The settings in the config at `url`, or the defaults when there's no file.
    public static func load(from url: URL) -> GridSettings {
        guard let data = try? Data(contentsOf: url) else { return .default }
        return GridSettings(configData: data)
    }

    /// What differs from the defaults, one phrase each, such as
    /// `max rows 4 (default 3)`. Empty when these are the defaults.
    public var differencesFromDefault: [String] {
        let defaults = GridSettings.default
        var differences: [String] = []
        if unevenStrategy != defaults.unevenStrategy {
            differences.append("uneven strategy \(unevenStrategy) (default \(defaults.unevenStrategy))")
        }
        if maxRows != defaults.maxRows { differences.append("max rows \(maxRows) (default \(defaults.maxRows))") }
        if maxColumns != defaults.maxColumns {
            differences.append("max columns \(maxColumns) (default \(defaults.maxColumns))")
        }
        if abs(preferredCellAspect - defaults.preferredCellAspect) > 1e-9 {
            differences.append("cell aspect \(preferredCellAspect) (default \(defaults.preferredCellAspect))")
        }
        if abs(emptyCellPenalty - defaults.emptyCellPenalty) > 1e-9 {
            differences.append("empty cell penalty \(emptyCellPenalty) (default \(defaults.emptyCellPenalty))")
        }
        if ordering != defaults.ordering {
            differences.append("ordering \(ordering) (default \(defaults.ordering))")
        }
        if cycleOnRepeat != defaults.cycleOnRepeat {
            differences.append("cycle on repeat \(cycleOnRepeat ? "on" : "off") (default on)")
        }
        return differences
    }
}
