import os

/// A value in the config file that tolerant decoding couldn't use, so it
/// ignored it: the setting keeps its default, or, for one entry of a list,
/// the entry is left out.
///
/// Ignoring a bad value keeps the rest of a hand-edited file working, but
/// silently ignoring it would leave the user wondering why their edit did
/// nothing. So every fallback is reported, and by default that means a
/// warning in the `config` log category naming the key.
struct ConfigFallback: Hashable, Sendable {
    /// Where the value sits in the file, such as `grid.maxColumns` or
    /// `snap.snapAreas.enabledZones[1]`.
    let keyPath: String
    /// The type Ruta expected there, such as `Int` or `SnapZone`.
    let expectedType: String

    /// Receives every fallback. By default, logs it with ``logWarning()``.
    ///
    /// A `Decodable` initializer can't take extra parameters, so this is how
    /// decoding reaches the reporter. It's a *task-local* value rather than
    /// a plain static so that a test can collect the fallbacks of its own
    /// decode with `ConfigFallback.$report.withValue(…)`, without affecting
    /// tests that run in parallel on other tasks.
    @TaskLocal static var report: @Sendable (ConfigFallback) -> Void = { $0.logWarning() }

    /// Writes a warning naming the key to the `config` log category.
    ///
    /// The key path and type come from Ruta's own schema, never from the
    /// user's values, so they're logged as public.
    func logWarning() {
        Logger.ruta(.config).warning(
            "Ignoring the config value at \(keyPath, privacy: .public): it isn't a valid \(expectedType, privacy: .public)"
        )
    }
}

extension ConfigFallback {
    /// A fallback for the value at `codingPath`, which should have been a `type`.
    ///
    /// Object keys are joined with dots and array positions written as
    /// subscripts, the way a person would point at the value in the file.
    init(at codingPath: [any CodingKey], expected type: Any.Type) {
        let keyPath = codingPath.reduce(into: "") { path, key in
            if let index = key.intValue {
                path += "[\(index)]"
            } else {
                path += path.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
        self.init(keyPath: keyPath, expectedType: String(describing: type))
    }
}
