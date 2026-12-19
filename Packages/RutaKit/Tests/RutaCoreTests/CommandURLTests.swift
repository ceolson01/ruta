import Foundation
import Testing

@testable import RutaCore

@Suite("Command URLs")
struct CommandURLTests {
    /// `string` parsed with `scheme`. Every string in these tests is a valid
    /// URL, so a typo fails the test rather than slipping through.
    func parse(_ string: String, scheme: String = "ruta") throws -> RutaURL {
        try RutaURL(try #require(URL(string: string)), scheme: scheme)
    }

    @Test("A run URL carries out the named command")
    func run() throws {
        #expect(try parse("ruta://run?command=tile-app") == .run(.tile(.frontmostApp)))
        #expect(try parse("ruta://run?command=snap-left-half") == .run(.snap(.leftHalf)))
        #expect(try parse("ruta://run/?command=undo") == .run(.undoLayout))
    }

    @Test("Parameters other than command go to the command")
    func parameters() throws {
        let id = UUID()
        #expect(try parse("ruta://run?command=tile-group&group=\(id.uuidString)") == .run(.tile(.group(id))))
        #expect(
            try parse("ruta://run?apps=a.one,b.two&command=tile-apps")
                == .run(.tile(.apps(bundleIDs: ["a.one", "b.two"]))))
    }

    @Test("A percent-encoded app list decodes")
    func percentEncoded() throws {
        #expect(
            try parse("ruta://run?command=tile-apps&apps=a.one%2Cb.two")
                == .run(.tile(.apps(bundleIDs: ["a.one", "b.two"]))))
    }

    @Test("The debug dump URL")
    func dump() throws {
        #expect(try parse("ruta-dev://debug/dump", scheme: "ruta-dev") == .dumpWindows)
        #expect(try parse("ruta-dev://debug/dump/", scheme: "ruta-dev") == .dumpWindows)
    }

    @Test("The scheme must be this build's, ignoring case")
    func scheme() throws {
        #expect(try parse("RUTA://run?command=undo") == .run(.undoLayout))
        #expect(throws: RutaURLError.wrongScheme("ruta")) {
            try parse("ruta://run?command=undo", scheme: "ruta-dev")
        }
        #expect(throws: RutaURLError.wrongScheme("https")) {
            try parse("https://run?command=undo")
        }
    }

    @Test(
        "Malformed URLs fail with a precise error",
        arguments: [
            ("ruta://walk?command=undo", RutaURLError.unknownRoute("walk")),
            ("ruta://", .unknownRoute("")),
            ("ruta://debug", .unknownRoute("debug")),
            ("ruta://debug/explode", .unknownRoute("debug/explode")),
            ("ruta://run", .missingCommand),
            ("ruta://run?command=", .missingCommand),
            ("ruta://run?commands=undo", .missingCommand),
            ("ruta://run?command=undo&command=restore", .invalidCommand(.repeatedParameter("command"))),
            ("ruta://run?command=fly", .invalidCommand(.unknownCommand("fly"))),
            ("ruta://run?command=undo&force=1", .invalidCommand(.unexpectedParameter("force"))),
            ("ruta://run?command=tile-group", .invalidCommand(.missingParameter("group"))),
        ])
    func malformed(url: String, error: RutaURLError) {
        #expect(throws: error) {
            try parse(url)
        }
    }

    @Test("Every command survives the trip through a URL")
    func roundTrip() throws {
        for (command, _, _) in CommandIdentifierTests.expected {
            var components = URLComponents()
            components.scheme = "ruta"
            components.host = "run"
            components.queryItems = [URLQueryItem(name: "command", value: command.identifier)] + command.parameters
            let url = try #require(components.url)
            #expect(try RutaURL(url, scheme: "ruta") == .run(command))
        }
    }
}
