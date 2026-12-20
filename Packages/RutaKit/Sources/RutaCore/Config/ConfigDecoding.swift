import CoreGraphics
import Foundation

// Tolerant decoding for the config types.
//
// The config file is meant to be edited by hand and may come from an older or
// newer Ruta. Strict decoding would reject the whole file over one typo, and
// the app would then keep running on defaults. So every key is optional and
// falls back to its default, and an unusable value (an unknown enum case, a
// string where a number belongs) falls back the same way instead of throwing.
// Each unusable value is reported as a `ConfigFallback`, which logs a warning
// naming the key, so a hand edit that had no effect can be tracked down.
//
// A missing key, or `null`, isn't reported: leaving a key out is the normal
// way to keep its default.
//
// The `CodingKeys` enums below keep the key names stable; encoding is still
// the compiler-synthesized one and writes every key.

extension KeyedDecodingContainer {
    /// The value for `key`, or `fallback` when the key is missing or its value
    /// can't be decoded as `T`.
    ///
    /// Swallowing the error is deliberate: one bad key must not discard the
    /// rest of the file. ``usableValue(_:)`` reports it instead.
    fileprivate func value<T: Decodable>(_ key: Key, default fallback: @autoclosure () -> T) -> T {
        usableValue(key) ?? fallback()
    }

    /// The value for `key`, or nil when the key is missing, `null`, or its
    /// value can't be decoded as `T`. The last case is reported as a
    /// ``ConfigFallback``.
    fileprivate func usableValue<T: Decodable>(_ key: Key) -> T? {
        do {
            return try decodeIfPresent(T.self, forKey: key)
        } catch {
            ConfigFallback.report(ConfigFallback(at: codingPath + [key], expected: T.self))
            return nil
        }
    }
}

/// A position in a JSON array, as a coding key, so that a ``ConfigFallback``
/// can name a single entry of a list.
private struct ArrayIndexKey: CodingKey {
    let index: Int

    var intValue: Int? { index }
    var stringValue: String { "Index \(index)" }

    init(_ index: Int) {
        self.index = index
    }

    init?(intValue: Int) {
        index = intValue
    }

    /// Array positions have no string form, so this always fails.
    init?(stringValue: String) {
        nil
    }
}

extension RutaConfig {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, general, gaps, grid, snap, groups, ignoredBundleIDs
    }

    /// Decodes a config tolerantly: a missing key or unusable value falls back
    /// to its default, and unusable values are reported as ``ConfigFallback``s.
    ///
    /// The result isn't validated yet; ``ConfigCodec`` calls
    /// ``validated()`` next.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = RutaConfig()
        self.init(
            schemaVersion: container.value(.schemaVersion, default: defaults.schemaVersion),
            general: container.value(.general, default: defaults.general),
            gaps: container.value(.gaps, default: defaults.gaps),
            grid: container.value(.grid, default: defaults.grid),
            snap: container.value(.snap, default: defaults.snap),
            groups: container.value(.groups, default: defaults.groups),
            ignoredBundleIDs: container.value(.ignoredBundleIDs, default: defaults.ignoredBundleIDs)
        )
    }
}

extension GeneralOptions {
    enum CodingKeys: String, CodingKey {
        case showMenuBarIcon
    }

    /// Decodes tolerantly: a missing key or unusable value falls back to its default.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GeneralOptions()
        self.init(showMenuBarIcon: container.value(.showMenuBarIcon, default: defaults.showMenuBarIcon))
    }
}

extension GapOptions {
    enum CodingKeys: String, CodingKey {
        case inner, screenEdge
    }

    /// Decodes tolerantly: a missing key or unusable value falls back to its default.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GapOptions()
        self.init(
            inner: container.value(.inner, default: defaults.inner),
            screenEdge: container.value(.screenEdge, default: defaults.screenEdge)
        )
    }
}

extension GridOptions {
    enum CodingKeys: String, CodingKey {
        case maxColumns, maxRows, preferredCellAspect, emptyCellPenalty, unevenStrategy, ordering, cycleOnRepeat
    }

    /// Decodes tolerantly: a missing key or unusable value, such as an
    /// unknown strategy name, falls back to its default.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GridOptions()
        self.init(
            maxColumns: container.value(.maxColumns, default: defaults.maxColumns),
            maxRows: container.value(.maxRows, default: defaults.maxRows),
            preferredCellAspect: container.value(.preferredCellAspect, default: defaults.preferredCellAspect),
            emptyCellPenalty: container.value(.emptyCellPenalty, default: defaults.emptyCellPenalty),
            unevenStrategy: container.value(.unevenStrategy, default: defaults.unevenStrategy),
            ordering: container.value(.ordering, default: defaults.ordering),
            cycleOnRepeat: container.value(.cycleOnRepeat, default: defaults.cycleOnRepeat)
        )
    }
}

extension SnapOptions {
    enum CodingKeys: String, CodingKey {
        case cycleOnRepeat, resizeStep, snapAreas
    }

    /// Decodes tolerantly: a missing key or unusable value falls back to its default.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SnapOptions()
        self.init(
            cycleOnRepeat: container.value(.cycleOnRepeat, default: defaults.cycleOnRepeat),
            resizeStep: container.value(.resizeStep, default: defaults.resizeStep),
            snapAreas: container.value(.snapAreas, default: defaults.snapAreas)
        )
    }
}

extension SnapAreaOptions {
    enum CodingKeys: String, CodingKey {
        case isEnabled, enabledZones, restoresSizeWhenDraggedAway
    }

    /// Decodes tolerantly: a missing key or unusable value falls back to its
    /// default, and an unknown zone name is left out of ``enabledZones``
    /// (and reported) while the known ones are kept.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SnapAreaOptions()
        // Decoded as raw strings so that one unknown zone (say, from a newer
        // Ruta) is dropped alone instead of failing the whole set.
        let zoneNames: [String]? = container.usableValue(.enabledZones)
        let zones = zoneNames.map { names in
            Set(
                names.enumerated().compactMap { index, name in
                    Self.zone(named: name, at: container.codingPath + [CodingKeys.enabledZones, ArrayIndexKey(index)])
                })
        }
        self.init(
            isEnabled: container.value(.isEnabled, default: defaults.isEnabled),
            enabledZones: zones ?? defaults.enabledZones,
            // Added after the first config files were written: a file
            // without it gets the default, so no schema bump is needed.
            restoresSizeWhenDraggedAway: container.value(
                .restoresSizeWhenDraggedAway, default: defaults.restoresSizeWhenDraggedAway)
        )
    }

    /// The zone called `name`, or nil (reported as a ``ConfigFallback`` at
    /// `codingPath`) when no zone has that name.
    private static func zone(named name: String, at codingPath: [any CodingKey]) -> SnapZone? {
        guard let zone = SnapZone(rawValue: name) else {
            ConfigFallback.report(ConfigFallback(at: codingPath, expected: SnapZone.self))
            return nil
        }
        return zone
    }
}

extension AppGroup {
    enum CodingKeys: String, CodingKey {
        case id, name, apps
    }

    /// Decodes tolerantly. A group with a missing `id` gets a fresh one. It
    /// isn't stable across loads until the config is saved again, which is
    /// acceptable for a file someone wrote by hand.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: container.value(.id, default: UUID()),
            name: container.value(.name, default: ""),
            apps: container.value(.apps, default: [])
        )
    }
}

extension AppIdentity {
    enum CodingKeys: String, CodingKey {
        case bundleID, name
    }

    /// Decodes tolerantly: a missing key or unusable value becomes an empty
    /// string. ``RutaConfig/validated()`` then drops apps without a bundle
    /// identifier.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            bundleID: container.value(.bundleID, default: ""),
            name: container.value(.name, default: "")
        )
    }
}
