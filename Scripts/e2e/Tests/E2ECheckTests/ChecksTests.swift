import Foundation
import Testing

@testable import E2ECheck

@Suite("Checks on hand-written dumps")
struct ChecksTests {
    private func context(gaps: Gaps = .default) throws -> Checks.Context {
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

    @Test("Gaps come from the config, with defaults for the rest")
    func gapsFromConfig() {
        let config = #"{"gaps":{"inner":12,"screenEdge":{"top":4,"left":6}}}"#
        #expect(Gaps(configData: Data(config.utf8)) == Gaps(inner: 12, top: 4, left: 6, bottom: 8, right: 8))
        #expect(Gaps(configData: Data("{}".utf8)) == .default)
        #expect(Gaps(configData: Data("nonsense".utf8)) == .default)
    }

    @Test("A dump from a newer format is refused")
    func schema() {
        let json = #"{"schemaVersion":2,"accessibility":"allApps","displays":[],"windows":[]}"#
        #expect(throws: DumpError.self) { try Dump.decode(Data(json.utf8)) }
    }
}
