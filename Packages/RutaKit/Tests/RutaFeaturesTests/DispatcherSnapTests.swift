import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: snapping", .timeLimit(.minutes(1)))
struct DispatcherSnapTests {
    typealias F = Fixtures

    let planner = SnapPlanner(gaps: GapOptions(), options: SnapOptions())
    let layout = ScreenLayout(displays: [F.mainDisplay])
    let start = F.cascadeFrame(1, on: F.mainDisplay)

    func harness() async -> DispatcherHarness {
        await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
    }

    @Test("Snap moves the focused window to the planner's frame")
    func snaps() async throws {
        let harness = await harness()
        let applied = try await harness.applied(.snap(.leftHalf))
        let expected = try #require(planner.frame(for: .leftHalf, variant: 0, window: start, layout: layout))
        #expect(harness.desktop.frame(of: 1) == expected)
        #expect(applied.plan == LayoutPlan([Placement(windowID: WindowID(rawValue: 1), frame: expected)]))
        #expect(applied.shape == nil)
    }

    @Test("Pressing again cycles ½ → ⅔ → ⅓, then wraps")
    func cycles() async throws {
        let harness = await harness()
        var widths: [CGFloat] = []
        var variants: [Int] = []
        for _ in 0..<4 {
            variants.append(try await harness.applied(.snap(.leftHalf)).variant)
            widths.append(try #require(harness.desktop.frame(of: 1)).width)
        }
        #expect(variants == [0, 1, 2, 0])
        let usable = F.mainArea.width
        #expect(abs(widths[0] - usable / 2) < 8)
        #expect(abs(widths[1] - usable * 2 / 3) < 8)
        #expect(abs(widths[2] - usable / 3) < 8)
        #expect(widths[3] == widths[0])
    }

    @Test("A window moved by hand between presses starts again at ½")
    func movedBetweenPresses() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.move(1, to: start)
        #expect(try await harness.applied(.snap(.leftHalf)).variant == 0)
    }

    @Test("Another snap action starts its own cycle")
    func otherAction() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.leftHalf))
        _ = try await harness.applied(.snap(.leftHalf))
        #expect(try await harness.applied(.snap(.rightHalf)).variant == 0)
        #expect(try await harness.applied(.snap(.leftHalf)).variant == 0)
    }

    @Test("An action that doesn't cycle stays at variant 0")
    func noCycle() async throws {
        let harness = await harness()
        #expect(try await harness.applied(.snap(.maximize)).variant == 0)
        #expect(try await harness.applied(.snap(.maximize)).variant == 0)
    }

    @Test("Next display with one display has nothing to do")
    func nextDisplayAlone() async throws {
        let harness = await harness()
        #expect(try await harness.run(.snap(.nextDisplay)) == .nothingToDo(.actionNotApplicable(.nextDisplay)))
        #expect(harness.desktop.frame(of: 1) == start)
    }

    @Test("Next display moves the window to the other display")
    func nextDisplay() async throws {
        let harness = await DispatcherHarness(
            FakeDesktop(displays: [F.mainDisplay, F.sideDisplay], windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.nextDisplay))
        let frame = try #require(harness.desktop.frame(of: 1))
        #expect(F.sideDisplay.frame.contains(frame))
    }

    @Test("Snap settings come from the current config")
    func usesCurrentConfig() async throws {
        let harness = await harness()
        // Not the defaults, so the frame shows these gaps were read.
        let gaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 20))
        harness.configuration.update { $0.gaps = gaps }
        _ = try await harness.applied(.snap(.maximize))
        #expect(harness.desktop.frame(of: 1) == F.mainDisplay.usableFrame(gaps: gaps))
    }
}
