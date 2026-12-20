import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: tiling", .timeLimit(.minutes(1)))
struct DispatcherTileTests {
    typealias F = Fixtures

    /// The planner the dispatcher builds from the default config.
    let planner = GridPlanner(options: GridOptions(), innerGap: GapOptions().inner)

    /// Distinct values, sorted.
    func distinct(_ values: [CGFloat]) -> [CGFloat] {
        Array(Set(values)).sorted()
    }

    @Test("Six windows tile into 2×3, each in its own cell")
    func sixWindows() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)))
        let layout = try await harness.applied(.tile(.frontmostApp))

        #expect(layout.shape == GridShape(rows: 2, columns: 3))
        #expect(layout.variant == 0)
        #expect(layout.failures.isEmpty)
        let frames = try (1...6).map { try #require(harness.desktop.frame(of: $0)) }
        #expect(distinct(frames.map(\.minY)).count == 2)
        #expect(distinct(frames.map(\.minX)).count == 3)
        #expect(frames.allSatisfy { F.mainArea.contains($0) })
        #expect(
            frames
                == layout.plan.placements.sorted { $0.windowID.rawValue < $1.windowID.rawValue }.map(\.frame))
    }

    @Test("Five windows: the focused one takes the leftover cell")
    func fiveWindows() async throws {
        let desktop = FakeDesktop(windows: F.cascade(5))
        desktop.focus(3)
        let harness = await DispatcherHarness(desktop)
        let layout = try await harness.applied(.tile(.frontmostApp))

        #expect(layout.shape == GridShape(rows: 2, columns: 3))
        let focused = try #require(desktop.frame(of: 3))
        let others = try [1, 2, 4, 5].map { try #require(desktop.frame(of: $0)) }
        #expect(focused.minX == F.mainArea.minX)
        #expect(focused.height == F.mainArea.height)
        #expect(others.allSatisfy { $0.height < focused.height / 2 + 1 })
    }

    @Test("Pressing again cycles through the ranked shapes, then wraps")
    func cycles() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)))
        let first = try await harness.applied(.tile(.frontmostApp))
        let ranked = planner.rankedShapes(count: 6, in: F.mainArea.size, orientation: .landscape)

        var presses = [first]
        for _ in 1...3 {
            presses.append(try await harness.applied(.tile(.frontmostApp)))
        }
        #expect(presses.map(\.variant) == [0, 1, 2, 0])
        #expect(presses.compactMap(\.shape) == [ranked[0], ranked[1], ranked[2], ranked[0]])
        #expect(Set(presses.prefix(3).compactMap(\.shape)).count == 3)
    }

    @Test("Moving a window between presses restarts the cycle")
    func movedBetweenPresses() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)))
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.move(4, to: CGRect(x: 300, y: 300, width: 640, height: 480))
        #expect(try await harness.applied(.tile(.frontmostApp)).variant == 0)
    }

    @Test("A window closing between presses restarts the cycle")
    func closedBetweenPresses() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)))
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.close(6)
        let second = try await harness.applied(.tile(.frontmostApp))
        #expect(second.variant == 0)
        #expect(second.plan.placements.count == 5)
    }

    @Test("Another command between presses restarts the cycle")
    func otherCommandBetween() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)))
        _ = try await harness.applied(.tile(.frontmostApp))
        try await harness.run(.toggleMark)
        #expect(try await harness.applied(.tile(.frontmostApp)).variant == 0)
    }

    @Test("Cycling compares with the frames the apps actually took")
    func adjustedFrames() async throws {
        let desktop = FakeDesktop(windows: F.cascade(6))
        // Like a terminal, every window drops to a whole number of 7×15-point cells.
        desktop.adjustFrames { frame in
            CGRect(
                x: frame.minX, y: frame.minY, width: (frame.width / 7).rounded(.down) * 7,
                height: (frame.height / 15).rounded(.down) * 15)
        }
        let harness = await DispatcherHarness(desktop)
        let first = try await harness.applied(.tile(.frontmostApp))
        #expect(
            first.report.actualFrames
                != Dictionary(uniqueKeysWithValues: first.plan.placements.map { ($0.windowID, $0.frame) }))
        #expect(try await harness.applied(.tile(.frontmostApp)).variant == 1)
    }

    @Test("Tiling leaves the configured gaps between windows and at the screen edges")
    func configuredGaps() async throws {
        let gaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 8))
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)), config: RutaConfig(gaps: gaps))
        let layout = try await harness.applied(.tile(.frontmostApp))

        let shape = try #require(layout.shape)
        let area = F.mainDisplay.usableFrame(gaps: gaps)
        let expected = GridPlanner(options: GridOptions(), innerGap: gaps.inner)
            .slotFrames(shape: shape, count: 6, in: area)
        #expect(Set(layout.plan.placements.map(\.frame)) == Set(expected))
    }

    @Test(
        "A square display keeps the grid's limits as named wherever its Dock is",
        arguments: [
            // The Dock down the left side: the visible frame, 1856×1895, is taller than wide.
            CGRect(x: 64, y: 25, width: 1856, height: 1895),
            // The Dock along the bottom: 1920×1831, wider than tall.
            CGRect(x: 0, y: 25, width: 1920, height: 1831),
        ])
    func squareDisplay(visibleFrame: CGRect) async throws {
        let display = Display(
            id: DisplayID(rawValue: 3), name: "Square", frame: CGRect(x: 0, y: 0, width: 1920, height: 1920),
            visibleFrame: visibleFrame, isPrimary: true)
        let harness = await DispatcherHarness(
            FakeDesktop(displays: [display], windows: F.cascade(12, on: display)))
        let layout = try await harness.applied(.tile(.frontmostApp))
        // Square counts as landscape, as it does for snapping: at most 4
        // columns and 3 rows, so 12 windows go 3×4, never 4×3.
        #expect(layout.shape == GridShape(rows: 3, columns: 4))
    }

    @Test("A portrait display swaps the grid's limits")
    func portraitDisplay() async throws {
        let display = Display(
            id: DisplayID(rawValue: 3), name: "Portrait", frame: CGRect(x: 0, y: 0, width: 1080, height: 1920),
            visibleFrame: CGRect(x: 0, y: 25, width: 1080, height: 1895), isPrimary: true)
        let harness = await DispatcherHarness(
            FakeDesktop(displays: [display], windows: F.cascade(10, on: display)))
        let layout = try await harness.applied(.tile(.frontmostApp))
        // At most 3 columns and 4 rows here, so 10 windows go 4×3.
        #expect(layout.shape == GridShape(rows: 4, columns: 3))
    }

    @Test("Cycling off: every press gives the best shape")
    func cyclingOff() async throws {
        var config = RutaConfig()
        config.grid.cycleOnRepeat = false
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(6)), config: config)
        #expect(try await harness.applied(.tile(.frontmostApp)).variant == 0)
        #expect(try await harness.applied(.tile(.frontmostApp)).variant == 0)
    }

    @Test("Ignored apps are never moved")
    func ignoredApps() async throws {
        let windows = F.cascade(2) + F.cascade(2, of: F.chrome, from: 3)
        let harness = await DispatcherHarness(
            FakeDesktop(windows: windows), config: RutaConfig(ignoredBundleIDs: ["com.google.Chrome"]))
        let layout = try await harness.applied(.tile(.allVisible))
        #expect(Set(layout.plan.windowIDs.map(\.rawValue)) == [1, 2])
        #expect(harness.desktop.frame(of: 3) == F.cascadeFrame(3, on: F.mainDisplay))
    }

    @Test("A group fills the grid in the group's app order")
    func groupOrder() async throws {
        let windows = F.cascade(1, of: F.chrome, from: 9) + F.cascade(2) + F.cascade(2, of: F.notes, from: 5)
        let group = AppGroup(
            name: "Notes and Terminal",
            apps: [
                AppIdentity(bundleID: "com.apple.Notes", name: "Notes"),
                AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal"),
            ])
        let harness = await DispatcherHarness(FakeDesktop(windows: windows), config: RutaConfig(groups: [group]))
        let layout = try await harness.applied(.tile(.group(group.id)))
        // Chrome is focused but not in the group, so slots go Notes, then Terminal.
        #expect(layout.plan.windowIDs.map(\.rawValue) == [5, 6, 1, 2])
        #expect(harness.desktop.frame(of: 9) == F.cascadeFrame(9, on: F.mainDisplay))
    }

    @Test("Picked apps fill the grid in the order picked")
    func pickedOrder() async throws {
        let windows = F.cascade(2) + F.cascade(2, of: F.chrome, from: 3)
        let harness = await DispatcherHarness(FakeDesktop(windows: windows))
        harness.desktop.activateWithoutFocus(F.notes)
        let layout = try await harness.applied(.tile(.apps(bundleIDs: ["com.google.Chrome", "com.apple.Terminal"])))
        #expect(layout.plan.windowIDs.map(\.rawValue) == [3, 4, 1, 2])
    }

    @Test("Marked windows tile in mark order, skipping closed ones")
    func markedWindows() async throws {
        let windows = F.cascade(3) + F.cascade(2, of: F.notes, from: 4)
        let harness = await DispatcherHarness(FakeDesktop(windows: windows))
        harness.desktop.activateWithoutFocus(F.chrome)
        for id: UInt32 in [5, 2, 3, 4] {
            harness.marks.toggle(WindowID(rawValue: id))
        }
        harness.desktop.close(3)
        let layout = try await harness.applied(.tile(.marked))
        #expect(layout.plan.windowIDs.map(\.rawValue) == [4, 5, 2])
    }

    @Test("Only the focused window's display is tiled")
    func targetDisplay() async throws {
        let windows = F.cascade(2, on: F.mainDisplay) + F.cascade(3, from: 3, on: F.sideDisplay)
        let desktop = FakeDesktop(displays: [F.mainDisplay, F.sideDisplay], windows: windows)
        desktop.focus(4)
        let harness = await DispatcherHarness(desktop)
        let layout = try await harness.applied(.tile(.frontmostApp))

        #expect(Set(layout.plan.windowIDs.map(\.rawValue)) == [3, 4, 5])
        let sideArea = F.sideDisplay.usableFrame(gaps: GapOptions())
        #expect(layout.plan.placements.allSatisfy { sideArea.contains($0.frame) })
        #expect(desktop.frame(of: 1) == F.cascadeFrame(1, on: F.mainDisplay))
    }

    @Test("Tiling the frontmost app reads only that app's windows")
    func readsOnlyFrontmostApp() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2) + F.cascade(2, of: F.chrome, from: 3)))
        _ = try await harness.applied(.tile(.frontmostApp))
        #expect(harness.desktop.calls.contains(.eligibleWindows([F.terminal.pid])))
    }

    @Test("Tiling a group reads only its running apps' windows")
    func readsOnlyGroupApps() async throws {
        let windows = F.cascade(2) + F.cascade(2, of: F.chrome, from: 3) + F.cascade(1, of: F.notes, from: 5)
        let group = AppGroup(
            name: "Terminal and Mail",
            apps: [
                AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal"),
                AppIdentity(bundleID: "com.apple.mail", name: "Mail"),
            ])
        let harness = await DispatcherHarness(FakeDesktop(windows: windows), config: RutaConfig(groups: [group]))
        harness.desktop.focus(5)
        let layout = try await harness.applied(.tile(.group(group.id)))
        #expect(Set(layout.plan.windowIDs.map(\.rawValue)) == [1, 2])
        let reads = harness.desktop.calls.filter { if case .eligibleWindows = $0 { true } else { false } }
        #expect(reads == [.eligibleWindows([F.terminal.pid])])
    }

    @Test("Tiling picked apps reads only those apps' windows")
    func readsOnlyPickedApps() async throws {
        let windows = F.cascade(2) + F.cascade(2, of: F.chrome, from: 3) + F.cascade(1, of: F.notes, from: 5)
        let harness = await DispatcherHarness(FakeDesktop(windows: windows))
        _ = try await harness.applied(.tile(.apps(bundleIDs: ["com.google.Chrome", "com.apple.Notes"])))
        let reads = harness.desktop.calls.filter { if case .eligibleWindows = $0 { true } else { false } }
        #expect(reads == [.eligibleWindows([F.chrome.pid, F.notes.pid])])
    }

    @Test("A group none of whose apps is running has nothing to tile")
    func groupNotRunning() async throws {
        let group = AppGroup(name: "Mail", apps: [AppIdentity(bundleID: "com.apple.mail", name: "Mail")])
        let harness = await DispatcherHarness(
            FakeDesktop(windows: F.cascade(2)), config: RutaConfig(groups: [group]))
        #expect(try await harness.run(.tile(.group(group.id))) == .nothingToDo(.noWindowsInScope))
        #expect(harness.desktop.calls.contains(.eligibleWindows([])))
    }
}
