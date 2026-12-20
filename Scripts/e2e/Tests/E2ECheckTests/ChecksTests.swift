import Foundation
import Testing

@testable import E2ECheck

@Suite("Checks on hand-written dumps")
struct ChecksTests {
    private func context(gaps: Gaps = SampleDump.gaps) throws -> Checks.Context {
        let dump = try SampleDump.make(frames: SampleDump.sixInTwoByThree, command: "tile-app", shape: (2, 3))
        return Checks.Context(hostBundleID: SampleDump.host, display: try #require(dump.displays.first), gaps: gaps)
    }

    @Test("A correct 2×3 grid of six passes")
    func sixInTwoByThree() throws {
        let dump = try SampleDump.make(frames: SampleDump.sixInTwoByThree, command: "tile-app", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 6, shape: .init(rows: 2, columns: 3), variant: 0)
        #expect(Checks.grid(dump, expecting: expectation, in: try context()) == [])
    }

    @Test("A second press passes when the shape changed")
    func cycledGrid() throws {
        let dump = try SampleDump.make(
            frames: SampleDump.sixInThreeByTwo, command: "tile-app", shape: (3, 2), variant: 1)
        let expectation = Checks.GridExpectation(
            windowCount: 6, differsFrom: .init(rows: 2, columns: 3), variant: 1)
        #expect(Checks.grid(dump, expecting: expectation, in: try context()) == [])
    }

    @Test("A second press that kept the shape fails")
    func uncycledGrid() throws {
        let dump = try SampleDump.make(
            frames: SampleDump.sixInTwoByThree, command: "tile-app", shape: (2, 3), variant: 1)
        let expectation = Checks.GridExpectation(
            windowCount: 6, differsFrom: .init(rows: 2, columns: 3), variant: 1)
        let problems = Checks.grid(dump, expecting: expectation, in: try context())
        #expect(problems.contains { $0.contains("didn't change the shape") })
    }

    @Test("Five windows give the focused one the whole left column")
    func fiveWindows() throws {
        let dump = try SampleDump.make(frames: SampleDump.fiveInTwoByThree, command: "tile-app", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 5, shape: .init(rows: 2, columns: 3), variant: 0)
        let problems = Checks.grid(dump, expecting: expectation, in: try context())
        #expect(problems == [], "\(problems)")
    }

    @Test("Five equal cells instead of an enlarged focused window fail")
    func fiveWindowsUniform() throws {
        var frames = SampleDump.sixInTwoByThree
        frames.remove(at: 3)  // the cell under the focused window
        let dump = try SampleDump.make(frames: frames, command: "tile-app", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 5, shape: .init(rows: 2, columns: 3), variant: 0)
        #expect(!Checks.grid(dump, expecting: expectation, in: try context()).isEmpty)
    }

    @Test("Gaps that differ from the config are noticed")
    func wrongGaps() throws {
        let dump = try SampleDump.make(frames: SampleDump.sixInTwoByThree, command: "tile-app", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 6, shape: .init(rows: 2, columns: 3), variant: 0)
        #expect(!Checks.grid(dump, expecting: expectation, in: try context(gaps: Gaps(all: 20))).isEmpty)
    }

    @Test("Overlapping windows fail")
    func overlap() throws {
        var frames = SampleDump.sixInTwoByThree
        frames[1] = SampleDump.Frame(x: 500, y: 45, width: 566, height: 528)
        let dump = try SampleDump.make(frames: frames, command: "tile-app", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 6, shape: .init(rows: 2, columns: 3), variant: 0)
        let problems = Checks.grid(dump, expecting: expectation, in: try context())
        #expect(problems.contains { $0.contains("overlaps") })
    }

    @Test("A window that didn't move is reported with its reason")
    func failedPlacement() throws {
        let dump = try SampleDump.make(
            frames: SampleDump.sixInTwoByThree, command: "tile-app", shape: (2, 3), failures: [102: "notMovable"])
        let expectation = Checks.GridExpectation(windowCount: 6, shape: .init(rows: 2, columns: 3), variant: 0)
        let problems = Checks.grid(dump, expecting: expectation, in: try context())
        #expect(problems.contains { $0.contains("102") && $0.contains("notMovable") })
    }

    @Test("A command that did nothing fails with its outcome")
    func nothingToDo() throws {
        let dump = try SampleDump.make(
            frames: SampleDump.sixInTwoByThree, command: "tile-app", outcome: "nothingToDo", shape: (2, 3))
        let expectation = Checks.GridExpectation(windowCount: 6, variant: 0)
        let problems = Checks.grid(dump, expecting: expectation, in: try context())
        #expect(problems.contains { $0.contains("nothingToDo") })
    }

    @Test("The left half is half the area wide, gaps included")
    func leftHalf() throws {
        let half = SampleDump.Frame(x: 8, y: 45, width: 852, height: 1064)
        let dump = try SampleDump.make(
            frames: [half] + SampleDump.fiveInTwoByThree.dropFirst(), command: "snap-left-half")
        #expect(Checks.leftHalf(dump, in: try context()) == [])
    }

    @Test("A snap that stopped short of the middle fails")
    func narrowLeftHalf() throws {
        let narrow = SampleDump.Frame(x: 8, y: 45, width: 565, height: 1064)
        let dump = try SampleDump.make(frames: [narrow], command: "snap-left-half")
        #expect(!Checks.leftHalf(dump, in: try context()).isEmpty)
    }

    @Test("Restored frames pass; a window left elsewhere fails")
    func restored() throws {
        let original = try SampleDump.make(frames: SampleDump.sixInTwoByThree, command: "undo")
        let saved = Checks.hostFrames(in: original, ownedBy: SampleDump.host)
        #expect(Checks.frames(original, restoredTo: saved, after: "undo", hostBundleID: SampleDump.host) == [])

        let moved = try SampleDump.make(frames: SampleDump.sixInThreeByTwo, command: "undo")
        let problems = Checks.frames(moved, restoredTo: saved, after: "undo", hostBundleID: SampleDump.host)
        #expect(problems.count >= 1)
    }

    @Test("Without Accessibility the harness refuses to run")
    func preflight() throws {
        let none = try SampleDump.make(frames: [], accessibility: "none", command: "tile-app")
        #expect(Checks.preflight(none)?.contains("no Accessibility") == true)
        let some = try SampleDump.make(frames: [], accessibility: "someApps", command: "tile-app")
        #expect(Checks.preflight(some) != nil)
        let all = try SampleDump.make(frames: [], command: "tile-app")
        #expect(Checks.preflight(all) == nil)
    }

    @Test("Gaps come from the config")
    func gapsFromConfig() {
        // A key the app doesn't know is ignored, as the app ignores it.
        let config = #"{"gaps":{"inner":12,"screenEdge":{"top":4,"left":6,"bottom":8,"right":10,"middle":1}}}"#
        #expect(Gaps(configData: Data(config.utf8)) == Gaps(inner: 12, top: 4, left: 6, bottom: 8, right: 10))
    }

    @Test(
        "A screen edge that's partial or has a bad value resets all four edges, as in the app",
        arguments: [
            #"{"top":4,"left":6}"#,
            #"{"top":4,"left":"6","bottom":8,"right":10}"#,
            #"{"top":4,"left":6,"bottom":null,"right":10}"#,
            #"{"top":4,"left":6,"bottom":8,"right":true}"#,
            #"[4,6,8,10]"#,
            "null",
        ])
    func partialScreenEdge(screenEdge: String) {
        // The app decodes screenEdge as one EdgeInsets: one bad edge and the
        // whole of it falls back. The inner gap is read on its own.
        let config = #"{"gaps":{"inner":12,"screenEdge":"# + screenEdge + "}}"
        #expect(Gaps(configData: Data(config.utf8)) == Gaps(inner: 12, top: 0, left: 0, bottom: 0, right: 0))
    }

    @Test("A bad inner gap falls back on its own", arguments: [#""wide""#, "true", "null"])
    func badInnerGap(inner: String) {
        let config = #"{"gaps":{"inner":"# + inner + #","screenEdge":{"top":4,"left":6,"bottom":8,"right":10}}}"#
        #expect(Gaps(configData: Data(config.utf8)) == Gaps(inner: 0, top: 4, left: 6, bottom: 8, right: 10))
    }

    @Test("A config without usable gaps gets the defaults", arguments: ["{}", #"{"gaps":5}"#, "nonsense", "[]"])
    func noUsableGaps(config: String) {
        #expect(Gaps(configData: Data(config.utf8)) == .default)
    }

    @Test("The default gaps are the app's: none")
    func defaultGaps() {
        #expect(Gaps.default == Gaps(all: 0))
    }

    @Test("With the default gaps a 2×3 grid is flush, as the README's example failure shows")
    func flushGrid() throws {
        // The sample display's visible frame is 1728×1080 at y 37, so the
        // first of six cells is a third of its width and half its height.
        let area = try context(gaps: .default).area
        let grid = try #require(
            ExpectedLayout.grid(shape: .init(rows: 2, columns: 3), windowCount: 6, in: area, innerGap: 0))
        #expect(grid.cells.first?.description == "(0, 37, 576×540)")
    }

    @Test("Tiling settings that aren't the defaults stop the run")
    func preflightGridSettings() throws {
        let all = try SampleDump.make(frames: [], command: "tile-app")
        #expect(GridSettings(configData: Data("{}".utf8)) == .default)
        #expect(GridSettings(configData: Data(#"{"grid":{"maxRows":3,"cycleOnRepeat":true}}"#.utf8)) == .default)

        let changed = GridSettings(
            configData: Data(#"{"grid":{"unevenStrategy":"stretch-last-row","maxRows":4,"cycleOnRepeat":false}}"#.utf8))
        let reason = try #require(Checks.preflight(all, grid: changed))
        #expect(reason.contains("default Tiling settings"))
        #expect(reason.contains("uneven strategy stretch-last-row"))
        #expect(reason.contains("max rows 4"))
        #expect(reason.contains("cycle on repeat off"))
        #expect(!reason.contains("max columns"))

        let aspect = GridSettings(configData: Data(#"{"grid":{"preferredCellAspect":2}}"#.utf8))
        #expect(Checks.preflight(all, grid: aspect)?.contains("cell aspect") == true)
    }

    @Test("Accessibility is reported before Tiling settings")
    func preflightOrder() throws {
        let none = try SampleDump.make(frames: [], accessibility: "none", command: "tile-app")
        let changed = GridSettings(configData: Data(#"{"grid":{"maxRows":4}}"#.utf8))
        #expect(Checks.preflight(none, grid: changed)?.contains("no Accessibility") == true)
    }

    @Test("Windows of two apps in one grid, grouped by app, pass")
    func groupedGrid() throws {
        // The focused window (first) and four more are the first app's.
        let owners =
            [SampleDump.host, SampleDump.host, SampleDump.host, SampleDump.host, SampleDump.host]
            + [SampleDump.host2, SampleDump.host2, SampleDump.host2]
        let dump = try SampleDump.make(
            frames: SampleDump.eightInTwoByFour, owners: owners, command: "tile-apps", shape: (2, 4))
        let expectation = Checks.GridExpectation(command: "tile-apps", windowCount: 8, variant: 0)
        let problems = Checks.groupedGrid(
            dump, apps: [SampleDump.host, SampleDump.host2], expecting: expectation, in: try context())
        #expect(problems == [], "\(problems)")
    }

    @Test("Apps interleaved across the grid are caught")
    func ungroupedGrid() throws {
        let owners =
            [SampleDump.host, SampleDump.host2, SampleDump.host, SampleDump.host2, SampleDump.host]
            + [SampleDump.host, SampleDump.host2, SampleDump.host]
        let dump = try SampleDump.make(
            frames: SampleDump.eightInTwoByFour, owners: owners, command: "tile-apps", shape: (2, 4))
        let expectation = Checks.GridExpectation(command: "tile-apps", windowCount: 8, variant: 0)
        let problems = Checks.groupedGrid(
            dump, apps: [SampleDump.host, SampleDump.host2], expecting: expectation, in: try context())
        #expect(problems.contains { $0.contains("aren't grouped by app") })
    }

    @Test("A dump one version ahead is read, and the keys it adds are ignored")
    func nextSchema() throws {
        let json =
            #"{"schemaVersion":2,"accessibility":"allApps","displays":[],"windows":[],"skippedWindows":[{"app":"X"}]}"#
        #expect(try Dump.decode(Data(json.utf8)).schemaVersion == 2)
    }

    @Test("A dump from a format beyond that is refused")
    func schema() {
        let json = #"{"schemaVersion":3,"accessibility":"allApps","displays":[],"windows":[]}"#
        #expect(throws: DumpError.self) { try Dump.decode(Data(json.utf8)) }
    }
}
