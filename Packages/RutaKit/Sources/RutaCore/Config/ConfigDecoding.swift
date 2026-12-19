import CoreGraphics
import Foundation

// Tolerant decoding for the config types.
//
// The config file is meant to be edited by hand and may come from an older or
// newer Ruta. Strict decoding would reject the whole file over one typo, and
// the app would then keep running on defaults. So every key is optional and
// falls back to its default, and an unusable value (an unknown enum case, a
// string where a number belongs) falls back the same way instead of throwing.
//
// The `CodingKeys` enums below keep the key names stable; encoding is still
// the compiler-synthesized one and writes every key.

extension KeyedDecodingContainer {
    /// The value for `key`, or `fallback` when the key is missing or its value
    /// can't be decoded as `T`.
    ///
    /// Swallowing the error is deliberate: one bad key must not discard the
    /// rest of the file. Callers that need to know what was dropped (the
    /// store) compare against a re-encoded copy instead.
    fileprivate func value<T: Decodable>(_ key: Key, default fallback: @autoclosure () -> T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback()
    }
}

extension RutaConfig {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, general, gaps, grid, snap, groups, ignoredBundleIDs
    }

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
        case isEnabled, enabledZones
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SnapAreaOptions()
        // Decoded as raw strings so that one unknown zone (say, from a newer
        // Ruta) is dropped alone instead of failing the whole set.
        let zones = container.value(.enabledZones, default: Optional<[String]>.none)
            .map { Set($0.compactMap(SnapZone.init(rawValue:))) }
        self.init(
            isEnabled: container.value(.isEnabled, default: defaults.isEnabled),
            enabledZones: zones ?? defaults.enabledZones
        )
    }
}

extension AppGroup {
    enum CodingKeys: String, CodingKey {
        case id, name, apps
    }

    /// A group with a missing `id` gets a fresh one. It isn't stable across
    /// loads until the config is saved again, which is acceptable for a file
    /// someone wrote by hand.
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

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            bundleID: container.value(.bundleID, default: ""),
            name: container.value(.name, default: "")
        )
    }
}
