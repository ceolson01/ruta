/// Why ``FileConfigStore`` couldn't produce a config.
public enum ConfigStoreError: Error, Hashable, Sendable {
    /// The file exists but isn't a usable config (for example, invalid JSON).
    ///
    /// The caller should keep running on its current config and tell the user,
    /// rather than overwrite a file someone may be halfway through editing.
    case corrupt(reason: String)
}
