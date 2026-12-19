import Foundation

/// Turns config files into ``RutaConfig`` values and back.
///
/// This is the one place that knows the whole pipeline, so the file store and
/// any other reader (a future import command, say) can't skip a stage:
/// parse → migrate → tolerant decode → validate.
public struct ConfigCodec: Sendable {
    private let migration: ConfigMigration

    /// A codec that upgrades old files with `migration`.
    ///
    /// - Parameter migration: Ruta's real migrations by default. Tests pass
    ///   synthetic steps to check the pipeline runs them.
    public init(migration: ConfigMigration = .standard) {
        self.migration = migration
    }

    /// Decodes config file contents.
    ///
    /// Throws only when the data can't be a config at all (not JSON, not an
    /// object, or a migration is missing). Individual bad values fall back to
    /// their defaults instead, each logged as a warning naming its key (see
    /// ``ConfigFallback``), and the result is ``RutaConfig/validated()``.
    public func decode(_ data: Data) throws(ConfigDecodingError) -> RutaConfig {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw .notAJSONObject
        }
        let migrated = try migration.migrate(json)
        do {
            let data = try JSONSerialization.data(withJSONObject: migrated)
            return try JSONDecoder().decode(RutaConfig.self, from: data).validated()
        } catch {
            throw .invalidConfig(String(describing: error))
        }
    }

    /// Encodes `config` the way it is stored: pretty-printed with sorted keys,
    /// so the file is pleasant to edit and diffs cleanly.
    public func encode(_ config: RutaConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(config)
    }
}
