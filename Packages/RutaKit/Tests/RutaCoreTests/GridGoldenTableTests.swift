import CoreGraphics
import Foundation
import Testing

@testable import RutaCore

/// Pins the shapes the default options choose, so a change to the scoring
/// that alters what people see has to change this table, and
/// `docs/grid-golden-table.md` with it, on purpose.
@Suite("Grid golden table")
struct GridGoldenTableTests {
    /// The shapes for one window count, as a repeat press cycles through them
    /// (best first, joined with " → "), on each display.
    struct Row: Sendable, CustomTestStringConvertible {
        let count: Int
        let largeDisplay: String
        let laptop: String
        /// 1440×2560, where the column and row limits swap.
        let portrait: String
        /// 2560×2880, which is portrait too, if only just.
        let nearSquare: String

        var testDescription: String { "\(count) windows" }
    }

    static let table = [
        Row(count: 1, largeDisplay: "1×1", laptop: "1×1", portrait: "1×1", nearSquare: "1×1"),
        Row(count: 2, largeDisplay: "1×2 → 2×1", laptop: "1×2 → 2×1", portrait: "2×1 → 1×2", nearSquare: "2×1 → 1×2"),
        Row(
            count: 3, largeDisplay: "2×2 → 1×3 → 3×1", laptop: "2×2 → 1×3 → 3×1", portrait: "3×1 → 2×2 → 1×3",
            nearSquare: "3×1 → 2×2 → 1×3"),
        Row(
            count: 4, largeDisplay: "2×2 → 2×3 → 1×4", laptop: "2×2 → 2×3 → 1×4", portrait: "4×1 → 2×2 → 2×3",
            nearSquare: "2×2 → 4×1 → 2×3"),
        Row(
            count: 5, largeDisplay: "2×3 → 3×2 → 2×4", laptop: "2×3 → 3×2 → 2×4", portrait: "3×2 → 2×3",
            nearSquare: "3×2 → 2×3"),
        Row(
            count: 6, largeDisplay: "2×3 → 3×2 → 2×4", laptop: "2×3 → 3×2 → 2×4", portrait: "3×2 → 2×3",
            nearSquare: "3×2 → 2×3"),
        Row(count: 7, largeDisplay: "2×4 → 3×3", laptop: "3×3 → 2×4", portrait: "4×2 → 3×3", nearSquare: "4×2 → 3×3"),
        Row(count: 8, largeDisplay: "2×4 → 3×3", laptop: "3×3 → 2×4", portrait: "4×2 → 3×3", nearSquare: "4×2 → 3×3"),
        Row(count: 9, largeDisplay: "3×3 → 3×4", laptop: "3×3 → 3×4", portrait: "3×3", nearSquare: "3×3"),
        Row(count: 10, largeDisplay: "3×4", laptop: "3×4", portrait: "4×3", nearSquare: "4×3"),
        Row(count: 11, largeDisplay: "3×4", laptop: "3×4", portrait: "4×3", nearSquare: "4×3"),
        Row(count: 12, largeDisplay: "3×4", laptop: "3×4", portrait: "4×3", nearSquare: "4×3"),
    ]

    /// `docs/grid-golden-table.md`, found from this source file's location.
    static let documentURL = URL(filePath: #filePath)
        .deletingLastPathComponent()  // RutaCoreTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // RutaKit
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // the repository
        .appending(path: "docs/grid-golden-table.md")

    /// The default options and the default gaps (none), as a fresh install has.
    let planner = GridFixtures.defaultPlanner()

    func plan(_ count: Int, on display: GridFixtures.TestDisplay, variant: Int = 0) -> TilePlan {
        planner.plan(
            windows: GridFixtures.cascadedWindows(count), in: display.area, orientation: display.orientation,
            variant: variant, appOrder: [])
    }

    /// Every shape a repeat press cycles through, best first, joined with " → ".
    func cycle(_ count: Int, on display: GridFixtures.TestDisplay) -> String {
        (0..<plan(count, on: display).variantCount)
            .map { plan(count, on: display, variant: $0).shape.description }
            .joined(separator: " → ")
    }

    @Test("Shapes on a large 3360×1890 display", arguments: table)
    func largeDisplay(row: Row) {
        #expect(cycle(row.count, on: GridFixtures.largeDisplay) == row.largeDisplay)
    }

    @Test("Shapes on a 1512×982 laptop display", arguments: table)
    func laptopDisplay(row: Row) {
        #expect(cycle(row.count, on: GridFixtures.laptop) == row.laptop)
    }

    @Test("Shapes on a 1440×2560 portrait display", arguments: table)
    func portraitDisplay(row: Row) {
        #expect(cycle(row.count, on: GridFixtures.portraitDisplay) == row.portrait)
    }

    @Test("Shapes on a 2560×2880 near-square display", arguments: table)
    func nearSquareDisplay(row: Row) {
        #expect(cycle(row.count, on: GridFixtures.nearSquareDisplay) == row.nearSquare)
    }

    @Test("The golden-table document shows the same shapes")
    func documentShapes() throws {
        let document = try String(contentsOf: Self.documentURL, encoding: .utf8)
        for row in Self.table {
            let line = "| \(row.count) | \(row.largeDisplay) | \(row.laptop) | \(row.portrait) | \(row.nearSquare) |"
            #expect(document.contains(line), "Missing or outdated table row: \(line)")
        }
    }

    @Test("The golden-table document sketches every shape a repeat press cycles to", arguments: 1...9)
    func documentLayouts(count: Int) throws {
        let document = try String(contentsOf: Self.documentURL, encoding: .utf8)
        let heading = "### \(count) window\(count == 1 ? "" : "s")\n"
        // The section runs from its heading to the next one at the same level.
        let section = try #require(
            document.components(separatedBy: "\n### ").first { "### \($0)\n".hasPrefix(heading) },
            "Missing section: \(heading)")
        let display = GridFixtures.largeDisplay
        let ordinals = ["first", "second", "third"]
        for variant in 0..<plan(count, on: display).variantCount {
            let plan = plan(count, on: display, variant: variant)
            let frames = plan.layout.placements.map(\.frame)
            let sketch = GridFixtures.sketch(frames, in: display.area, gap: planner.innerGap)
            let block = "#### \(plan.shape), \(ordinals[variant]) press\n\n```\n\(sketch)\n```"
            #expect(section.contains(block), "Missing or outdated sketch for \(count) windows:\n\(block)")
        }
    }
}
