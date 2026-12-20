import AppKit
import E2ECheck
import Foundation

/// The running Ruta Dev, driven the way a script would: through its URL scheme.
struct RutaDev: Sendable {
    static let bundleID = "com.curtisolson.Ruta.dev"
    private static let scheme = "ruta-dev"

    /// Where Ruta Dev writes its dump (`docs/debug-dump.md`).
    static var dumpFileURL: URL {
        URL.homeDirectory.appending(path: "Library/Logs/Ruta/windows.json")
    }

    /// Where Ruta Dev keeps its config. The folder is the app's name.
    static var configFileURL: URL {
        URL.homeDirectory.appending(path: "Library/Application Support/Ruta Dev/config.json")
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    private let watcher: DumpWatcher

    init(watcher: DumpWatcher) {
        self.watcher = watcher
    }

    /// Runs `command` (`tile-app`, `snap-left-half`, `undo`, …) and returns
    /// the dump taken after it finished.
    ///
    /// The dump waits in Ruta's command queue, so it can't describe a state
    /// from before the command.
    func run(_ command: String) async throws -> Dump {
        try await open("\(Self.scheme)://run?command=\(command)")
        return try await dump()
    }

    /// A dump of what Ruta sees now.
    func dump() async throws -> Dump {
        try await watcher.dump { try await open("\(Self.scheme)://debug/dump") }
    }

    /// Opens `url` in Ruta Dev without bringing it to the front, so the host
    /// stays frontmost: the `tile-app` command acts on the frontmost app.
    private func open(_ url: String) async throws {
        guard let url = URL(string: url) else { throw E2EError("\(url) isn't a URL.") }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else {
            throw E2EError("macOS doesn't know an app with the bundle ID \(Self.bundleID).")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
    }
}
