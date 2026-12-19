import Foundation
import Testing

@testable import RutaCore

@Suite("Command identifiers")
struct CommandIdentifierTests {
    static let groupID = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF") ?? UUID()

    /// Every command, with the identifier and parameters it must have.
    /// Scripts and saved hotkeys depend on these names, so they're spelled
    /// out here rather than derived.
    static let expected: [(RutaCommand, String, [URLQueryItem])] =
        SnapAction.allCases.map { (.snap($0), "snap-\($0.rawValue)", []) } + [
            (.restore, "restore", []),
            (.tile(.frontmostApp), "tile-app", []),
            (.tile(.allVisible), "tile-all", []),
            (.tile(.marked), "tile-marked", []),
            (.tile(.group(groupID)), "tile-group", [URLQueryItem(name: "group", value: groupID.uuidString)]),
            (
                .tile(.apps(bundleIDs: ["com.apple.Terminal", "com.google.Chrome"])), "tile-apps",
                [URLQueryItem(name: "apps", value: "com.apple.Terminal,com.google.Chrome")]
            ),
            (.toggleMark, "toggle-mark", []),
            (.clearMarks, "clear-marks", []),
            (.undoLayout, "undo", []),
        ]

    @Test("Every command has its documented identifier and parameters")
    func identifiers() {
        for (command, identifier, parameters) in Self.expected {
            #expect(command.identifier == identifier)
            #expect(command.parameters == parameters)
        }
    }

    @Test("A few snap identifiers, spelled out")
    func snapExamples() {
        #expect(RutaCommand.snap(.leftHalf).identifier == "snap-left-half")
        #expect(RutaCommand.snap(.maximize).identifier == "snap-maximize")
        #expect(RutaCommand.snap(.nextDisplay).identifier == "snap-next-display")
    }

    @Test("Every command parses back from its identifier and parameters")
    func roundTrip() throws {
        for (command, _, _) in Self.expected {
            #expect(try RutaCommand(identifier: command.identifier, parameters: command.parameters) == command)
        }
    }

    @Test("Identifiers are unique, so no two commands can be confused")
    func unique() {
        let identifiers = Self.expected.map(\.1)
        #expect(Set(identifiers).count == identifiers.count)
    }

    @Test("A group UUID parses in lowercase too")
    func lowercaseUUID() throws {
        let command = try RutaCommand(
            identifier: "tile-group",
            parameters: [URLQueryItem(name: "group", value: Self.groupID.uuidString.lowercased())])
        #expect(command == .tile(.group(Self.groupID)))
    }

    @Test("Spaces around picked apps are ignored, and the order is kept")
    func appsWithSpaces() throws {
        let command = try RutaCommand(
            identifier: "tile-apps", parameters: [URLQueryItem(name: "apps", value: " b.app , a.app")])
        #expect(command == .tile(.apps(bundleIDs: ["b.app", "a.app"])))
    }

    @Test(
        "Malformed input fails with a precise error",
        arguments: [
            ("snap-sideways", [], CommandParseError.unknownCommand("snap-sideways")),
            ("snap-", [], .unknownCommand("snap-")),
            ("", [], .unknownCommand("")),
            ("Tile-App", [], .unknownCommand("Tile-App")),
            ("tile-group", [], .missingParameter("group")),
            (
                "tile-group", [URLQueryItem(name: "group", value: "not-a-uuid")],
                .invalidValue(parameter: "group", value: "not-a-uuid")
            ),
            ("tile-group", [URLQueryItem(name: "group", value: nil)], .invalidValue(parameter: "group", value: "")),
            ("tile-apps", [], .missingParameter("apps")),
            ("tile-apps", [URLQueryItem(name: "apps", value: "")], .invalidValue(parameter: "apps", value: "")),
            ("tile-apps", [URLQueryItem(name: "apps", value: "a,,b")], .invalidValue(parameter: "apps", value: "a,,b")),
            ("tile-apps", [URLQueryItem(name: "apps", value: "a,")], .invalidValue(parameter: "apps", value: "a,")),
            ("tile-app", [URLQueryItem(name: "group", value: "x")], .unexpectedParameter("group")),
            (
                "tile-group",
                [URLQueryItem(name: "group", value: groupID.uuidString), URLQueryItem(name: "grup", value: "x")],
                .unexpectedParameter("grup")
            ),
            (
                "tile-apps", [URLQueryItem(name: "apps", value: "a"), URLQueryItem(name: "apps", value: "b")],
                .repeatedParameter("apps")
            ),
        ] as [(String, [URLQueryItem], CommandParseError)])
    func malformed(identifier: String, parameters: [URLQueryItem], error: CommandParseError) {
        #expect(throws: error) {
            try RutaCommand(identifier: identifier, parameters: parameters)
        }
    }
}
