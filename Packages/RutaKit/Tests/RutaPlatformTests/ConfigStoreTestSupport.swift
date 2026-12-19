import Foundation

/// A config file path in a fresh temporary directory, plus the ways an editor
/// can write the file. Each test makes its own and calls ``remove()`` when done.
///
/// The writers matter: a store has to notice every one of them, and each looks
/// different to the kernel (see `FileConfigStore`).
struct TemporaryConfigFile {
    let directory = FileManager.default.temporaryDirectory.appending(
        path: "RutaConfigStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    var url: URL { directory.appending(path: "config.json", directoryHint: .notDirectory) }

    var path: String { url.path(percentEncoded: false) }

    func remove() { try? FileManager.default.removeItem(at: directory) }

    /// Saves the way Ruta and most editors do: writes a new file, then renames
    /// it over the old one. The path ends up naming a different file.
    func replaceAtomically(with text: String) throws {
        try createDirectory()
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    /// Saves the way nano, shell redirection and editors with atomic saving
    /// turned off do: truncates the file and writes into it. The path keeps
    /// naming the same file. Creates the file if it doesn't exist.
    func overwriteInPlace(with text: String) throws {
        try createDirectory()
        try Data(text.utf8).write(to: url)
    }

    /// Adds `text` to the end of the existing file.
    func append(_ text: String) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    func delete() throws {
        try FileManager.default.removeItem(at: url)
    }

    private func createDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}

/// Config file text that sets only `maxColumns`, so tests can tell edits apart.
func configText(maxColumns: Int) -> String {
    #"{"grid": {"maxColumns": \#(maxColumns)}}"#
}
