import Foundation
import RutaCore
import os

/// Carries out URLs in Ruta's scheme: `<scheme>://run?command=…` runs a
/// command, and in Debug builds `<scheme>://debug/dump` writes the debug
/// dump.
///
/// Parsing is `RutaURL`'s job, in RutaCore, where it's unit-tested. This type
/// only knows the build's scheme and what to do with each kind of URL. The
/// app delegate hands it every URL macOS opens with Ruta
/// (`application(_:open:)`).
final class URLHandler {
    /// This build's scheme, `ruta` or `ruta-dev`; nil if Info.plist lacks it.
    private let scheme: String?
    private let perform: @MainActor (RutaCommand) -> Void
    private let dumpWindows: (@MainActor () -> Void)?
    private let logger = Logger.ruta(.app)

    /// - Parameters:
    ///   - scheme: The scheme URLs must use. Debug and Release builds have
    ///     different ones, so a URL meant for one never drives the other.
    ///   - perform: Runs a command.
    ///   - dumpWindows: Writes the debug dump; nil in Release builds, which
    ///     don't offer it because the dump contains window titles.
    init(
        scheme: String?, perform: @escaping @MainActor (RutaCommand) -> Void,
        dumpWindows: (@MainActor () -> Void)?
    ) {
        self.scheme = scheme
        self.perform = perform
        self.dumpWindows = dumpWindows
    }

    /// Carries out `url`, or logs why it can't.
    func handle(_ url: URL) {
        guard let scheme else {
            logger.fault("Ignoring \(url.absoluteString, privacy: .public): Info.plist has no RutaURLScheme")
            return
        }
        do {
            switch try RutaURL(url, scheme: scheme) {
            case .run(let command):
                logger.info("Running \(command.identifier, privacy: .public) from a URL")
                perform(command)
            case .dumpWindows:
                guard let dumpWindows else {
                    logger.notice(
                        "Ignoring \(url.absoluteString, privacy: .public): debug URLs work only in Debug builds")
                    return
                }
                dumpWindows()
            }
        } catch {
            logger.error(
                "Ignoring \(url.absoluteString, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }
}
