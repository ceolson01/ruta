import Foundation

@testable import E2ECheck

/// Builds dumps by hand, in the format `docs/debug-dump.md` describes, for the
/// checks to read. The frames in the tests are written out as numbers rather
/// than computed, so a mistake in ``ExpectedLayout`` can't hide itself.
enum SampleDump {
    static let host = "com.curtisolson.ruta-e2e-host"
    static let host2 = "com.curtisolson.ruta-e2e-host2"

    /// A 1728×1117 display whose visible frame starts below a 37 pt menu bar.
    static let display = """
        {"frame":{"height":1117,"width":1728,"x":0,"y":0},"id":1,"isPrimary":true,"name":"Built-in",
         "visibleFrame":{"height":1080,"width":1728,"x":0,"y":37}}
        """

    struct Frame {
        let x: Double
        let y: Double
        let width: Double
        let height: Double

        var json: String { "{\"height\":\(height),\"width\":\(width),\"x\":\(x),\"y\":\(y)}" }
    }

    /// A dump of host windows "E2E 1"…, the last command, and optionally a layout.
    /// `owners` gives each window's bundle ID, in order; windows past its end
    /// belong to ``host``.
    static func make(
        frames: [Frame], owners: [String] = [], focused: Int = 1, accessibility: String = "allApps",
        command: String, outcome: String = "applied",
        shape: (rows: Int, columns: Int)? = nil, variant: Int = 0, failures: [Int: String] = [:]
    ) throws -> Dump {
        let windows = frames.enumerated().map { index, frame in
            """
            {"app":{"bundleID":"\(owners.indices.contains(index) ? owners[index] : host)","name":"Ruta E2E Host","pid":900},"frame":\(frame.json),
             "id":\(100 + index),"isFocused":\(index + 1 == focused),"title":"E2E \(index + 1)"}
            """
        }
        let placements = frames.enumerated().map { index, frame in
            let failure = failures[100 + index].map { ",\"failure\":\"\($0)\"" } ?? ""
            return "{\"actualFrame\":\(frame.json),\"target\":\(frame.json),\"windowID\":\(100 + index)\(failure)}"
        }
        let shapeJSON = shape.map { ",\"shape\":{\"columns\":\($0.columns),\"rows\":\($0.rows)}" } ?? ""
        let json = """
            {"schemaVersion":1,"writtenAt":"2026-12-20T10:00:00Z","accessibility":"\(accessibility)",
             "displays":[\(display)],"focusedWindowID":\(99 + focused),
             "frontmostApp":{"bundleID":"\(host)","name":"Ruta E2E Host","pid":900},
             "windows":[\(windows.joined(separator: ","))],
             "lastCommand":{"command":"\(command)","outcome":"\(outcome)","parameters":{},"summary":"sample"},
             "lastLayout":{"command":"\(command)","parameters":{},"placements":[\(placements.joined(separator: ","))],
              "variant":\(variant)\(shapeJSON)}}
            """
        return try Dump.decode(Data(json.utf8))
    }

    /// The gaps the sample frames below were laid out with: 8 points
    /// everywhere, not the app's defaults (none), so the checks' gap math is
    /// tested too.
    static let gaps = Gaps(all: 8)

    /// Six windows in a 2×3 grid on the display above, with ``gaps``:
    /// the area is 1712×1064 at (8, 45), so cells are 565⅓×528.
    static let sixInTwoByThree: [Frame] = [
        Frame(x: 8, y: 45, width: 565, height: 528),
        Frame(x: 581, y: 45, width: 566, height: 528),
        Frame(x: 1155, y: 45, width: 565, height: 528),
        Frame(x: 8, y: 581, width: 565, height: 528),
        Frame(x: 581, y: 581, width: 566, height: 528),
        Frame(x: 1155, y: 581, width: 565, height: 528),
    ]

    /// The same six in a 3×2 grid: cells are 852×349⅓.
    static let sixInThreeByTwo: [Frame] = [
        Frame(x: 8, y: 45, width: 852, height: 349),
        Frame(x: 868, y: 45, width: 852, height: 349),
        Frame(x: 8, y: 402, width: 852, height: 350),
        Frame(x: 868, y: 402, width: 852, height: 350),
        Frame(x: 8, y: 760, width: 852, height: 349),
        Frame(x: 868, y: 760, width: 852, height: 349),
    ]

    /// Eight windows in a 2×4 grid, 1712 wide: cells are 422×528.
    static let eightInTwoByFour: [Frame] = [
        Frame(x: 8, y: 45, width: 422, height: 528),
        Frame(x: 438, y: 45, width: 422, height: 528),
        Frame(x: 868, y: 45, width: 422, height: 528),
        Frame(x: 1298, y: 45, width: 422, height: 528),
        Frame(x: 8, y: 581, width: 422, height: 528),
        Frame(x: 438, y: 581, width: 422, height: 528),
        Frame(x: 868, y: 581, width: 422, height: 528),
        Frame(x: 1298, y: 581, width: 422, height: 528),
    ]

    /// Five windows in 2×3: the focused one (first) takes the whole left column.
    static let fiveInTwoByThree: [Frame] = [
        Frame(x: 8, y: 45, width: 565, height: 1064),
        Frame(x: 581, y: 45, width: 566, height: 528),
        Frame(x: 1155, y: 45, width: 565, height: 528),
        Frame(x: 581, y: 581, width: 566, height: 528),
        Frame(x: 1155, y: 581, width: 565, height: 528),
    ]
}
