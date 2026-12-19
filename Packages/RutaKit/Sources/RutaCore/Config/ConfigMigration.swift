import Foundation
import os

/// Why a config file couldn't be turned into a ``RutaConfig``.
public enum ConfigDecodingError: Error, Hashable, Sendable {
    /// The data isn't JSON, or its top level isn't an object.
    case notAJSONObject
    /// The file needs migrating from `version`, but no step is registered for it.
    case missingMigrationStep(fromVersion: Int)
    /// The JSON is well formed but isn't a config.
    case invalidConfig(String)
}

/// Upgrades the raw JSON of older config files to the current schema.
///
/// Migration works on the JSON dictionary, not on ``RutaConfig``, because an
/// old file may have keys the current type no longer has. Each step upgrades
/// the dictionary by exactly one version, so a file from version 1 reaches
/// version 4 by running the 1→2, 2→3 and 3→4 steps in order, and each step
/// only has to know about its own change.
///
/// Files from a *newer* Ruta are not rejected: they are decoded on a best-effort
/// basis (unknown keys are ignored, bad values fall back to defaults) and a
/// warning is logged.
public struct ConfigMigration: Sendable {
    /// Upgrades a config dictionary from one schema version to the next.
    public typealias Step = @Sendable (inout [String: Any]) -> Void

    /// The version migration brings files up to.
    public let currentVersion: Int
    /// The step that upgrades *from* the key's version to the next one.
    private let steps: [Int: Step]

    /// - Parameters:
    ///   - currentVersion: Defaults to ``RutaConfig/currentSchemaVersion``.
    ///   - steps: Steps keyed by the version they upgrade from. Tests inject
    ///     synthetic steps; Ruta's real ones are in ``standard``.
    public init(currentVersion: Int = RutaConfig.currentSchemaVersion, steps: [Int: Step] = [:]) {
        self.currentVersion = currentVersion
        self.steps = steps
    }

    /// Ruta's real migrations. Empty today: version 1 is the only version.
    /// Add `1: { json in … }` here when the schema changes to version 2.
    public static let standard = ConfigMigration()

    /// Runs every step between the file's version and ``currentVersion`` and
    /// returns the upgraded dictionary.
    ///
    /// A missing `schemaVersion` means version 1. The result is always stamped
    /// with ``currentVersion``, including for newer files, because decoding
    /// them reduces the data to what this build understands.
    public func migrate(_ input: [String: Any]) throws(ConfigDecodingError) -> [String: Any] {
        var json = input
        let originalVersion = (json["schemaVersion"] as? Int) ?? 1

        if originalVersion > currentVersion {
            Logger.ruta(.config).warning(
                "Config schema \(originalVersion) is newer than supported \(self.currentVersion); decoding best-effort"
            )
        } else {
            for version in originalVersion..<currentVersion {
                guard let step = steps[version] else {
                    throw .missingMigrationStep(fromVersion: version)
                }
                step(&json)
            }
        }
        json["schemaVersion"] = currentVersion
        return json
    }
}
