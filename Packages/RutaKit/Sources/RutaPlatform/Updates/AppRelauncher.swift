import Foundation
import RutaCore
import os

/// Opens an app again once this process has quit, so an update takes effect.
///
/// The app can't open its own successor while it runs: two copies would
/// compete for the hotkeys, and the new one would read the config before the
/// old one had finished saving it. So a small shell process waits and opens
/// it. It doesn't poll: it reads from a pipe that only this process holds
/// open, and that read ends the moment this process is gone.
@MainActor
public final class AppRelauncher {
    private let app: URL
    /// Kept so the pipe stays open for as long as this process runs.
    private var pipe: Pipe?

    /// - Parameter app: The app to open.
    public init(app: URL) {
        self.app = app
    }

    /// Arranges for the app to open after this process quits. Quitting is up
    /// to the caller.
    ///
    /// If the waiting process can't start, Ruta doesn't come back by itself.
    /// The update is in place by then, so opening Ruta by hand still works.
    public func openAfterQuit() {
        let pipe = Pipe()
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        // `-n`, because macOS may still list the old copy for a moment and
        // would bring that one forward instead of opening the new one.
        shell.arguments = ["-c", #"read -r _; exec /usr/bin/open -n "$0""#, app.path(percentEncoded: false)]
        shell.standardInput = pipe
        do {
            try shell.run()
            self.pipe = pipe
        } catch {
            Logger.ruta(.updates).error("Can't open Ruta again after quitting: \(error, privacy: .public)")
        }
    }
}
