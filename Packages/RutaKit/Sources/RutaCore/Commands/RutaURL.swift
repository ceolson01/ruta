import Foundation

/// What a URL in Ruta's scheme asks for.
///
/// Other programs drive Ruta through URLs: a shell script, a Shortcut, or the
/// end-to-end tests (`open -g 'ruta://run?command=tile-app'`). Parsing lives
/// here, as a pure function, so every rule is unit-tested; the app only
/// decides what to do with the result.
///
/// The scheme differs per build (`ruta` for Release, `ruta-dev` for Debug),
/// so a URL meant for one build never drives the other. The app reads its
/// own from Info.plist and passes it in.
///
/// | URL | Meaning |
/// |---|---|
/// | `<scheme>://run?command=<identifier>&<parameters>` | ``run(_:)``; see ``RutaCommand/identifier`` |
/// | `<scheme>://debug/dump` | ``dumpWindows`` |
public enum RutaURL: Hashable, Sendable {
    /// Carry out a command, as a hotkey would.
    case run(RutaCommand)
    /// Write a snapshot of what Ruta sees to a file, for tests and debugging.
    /// Only Debug builds honour it, because the dump contains window titles;
    /// that decision belongs to the app.
    case dumpWindows

    /// Parses `url`, which must use `scheme`.
    ///
    /// - Parameter scheme: This build's URL scheme. Schemes are compared
    ///   ignoring case, as RFC 3986 says.
    /// - Throws: ``RutaURLError`` naming what's wrong.
    public init(_ url: URL, scheme: String) throws(RutaURLError) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let urlScheme = components.scheme, urlScheme.caseInsensitiveCompare(scheme) == .orderedSame
        else {
            throw .wrongScheme(url.scheme)
        }
        // `ruta://run` has host "run" and an empty path; `ruta://debug/dump`
        // has host "debug" and path "/dump". A trailing slash changes nothing.
        var route = (components.host ?? "") + components.path
        while route.hasSuffix("/") { route.removeLast() }

        switch route {
        case "run":
            self = .run(try Self.command(from: components.queryItems ?? []))
        case "debug/dump":
            self = .dumpWindows
        default:
            throw .unknownRoute(route)
        }
    }

    /// The command named by the `command` query item, with every other item
    /// as its parameters.
    private static func command(from items: [URLQueryItem]) throws(RutaURLError) -> RutaCommand {
        let named = items.filter { $0.name == "command" }
        guard let identifier = named.first?.value, !identifier.isEmpty else { throw .missingCommand }
        guard named.count == 1 else { throw .invalidCommand(.repeatedParameter("command")) }
        do {
            return try RutaCommand(identifier: identifier, parameters: items.filter { $0.name != "command" })
        } catch {
            throw .invalidCommand(error)
        }
    }
}

/// Why a URL couldn't be turned into a ``RutaURL``.
public enum RutaURLError: Error, Hashable, Sendable {
    /// The URL isn't in this build's scheme. Holds the scheme it had, if any.
    case wrongScheme(String?)
    /// The part after `://` isn't `run` or `debug/dump`.
    case unknownRoute(String)
    /// A `run` URL without a `command` query item.
    case missingCommand
    /// The command or its parameters are wrong.
    case invalidCommand(CommandParseError)
}
