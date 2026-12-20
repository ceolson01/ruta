import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Snap drop rules")
struct SnapDropRulesTests {
    typealias F = Fixtures

    /// Terminal window 1 and Chrome window 2.
    func desktop() -> FakeDesktop {
        FakeDesktop(windows: F.cascade(1) + F.cascade(1, of: F.chrome, from: 2))
    }

    /// What the rules say about window `id` of `owner`: the window's ID, or
    /// why it may not be snapped.
    func verdict(
        _ id: UInt32, of owner: RunningApplication, on desktop: FakeDesktop, config: RutaConfig = .default
    ) async -> Result<WindowID, SnapDropRefusal> {
        do throws(SnapDropRefusal) {
            let window = try await SnapDropRules(config: config)
                .window(WindowID(rawValue: id), ownedBy: owner.pid, from: desktop)
            return .success(window.id)
        } catch {
            return .failure(error)
        }
    }

    // MARK: Which windows

    @Test("An eligible window of an app that isn't ignored may be snapped, reading only its app")
    func eligibleWindow() async {
        let desktop = desktop()
        #expect(await verdict(1, of: F.terminal, on: desktop) == .success(WindowID(rawValue: 1)))
        #expect(desktop.calls == [.eligibleWindows([F.terminal.pid])])
    }

    @Test("An ignored app's window may not be")
    func ignoredApp() async {
        let config = RutaConfig(ignoredBundleIDs: ["com.google.Chrome"])
        #expect(
            await verdict(2, of: F.chrome, on: desktop(), config: config) == .failure(.ignoredApp("com.google.Chrome")))
        #expect(await verdict(1, of: F.terminal, on: desktop(), config: config) == .success(WindowID(rawValue: 1)))
    }

    @Test("A window that isn't its owner's, closed, or on another Space is gone")
    func windowGone() async {
        let desktop = desktop()
        #expect(await verdict(2, of: F.terminal, on: desktop) == .failure(.windowGone))
        desktop.moveToOtherSpace(2)
        #expect(await verdict(2, of: F.chrome, on: desktop) == .failure(.windowGone))
        desktop.close(1)
        #expect(await verdict(1, of: F.terminal, on: desktop) == .failure(.windowGone))
    }

    @Test("A window of an app that refuses Ruta's requests counts as gone")
    func refusingApp() async {
        let desktop = desktop()
        desktop.setAccess(.someApps, refusing: [F.chrome.pid])
        #expect(await verdict(2, of: F.chrome, on: desktop) == .failure(.windowGone))
    }

    @Test("Without any access, nothing can be read")
    func noAccess() async {
        let desktop = desktop()
        desktop.setAccess(.none)
        #expect(await verdict(1, of: F.terminal, on: desktop) == .failure(.unreadable(.accessibilityNotTrusted)))
    }

    // MARK: The frame

    @Test("A drop takes the first size, with the configured gaps")
    func firstSizeWithGaps() throws {
        let gaps = GapOptions(inner: 20, screenEdge: EdgeInsets(all: 30))
        let config = RutaConfig(gaps: gaps)
        let window = F.cascadeFrame(1, on: F.mainDisplay)
        let planner = SnapPlanner(gaps: gaps, options: config.snap)
        for action in SnapZone.allCases.map(\.action) {
            let expected = try #require(planner.frame(for: action, variant: 0, window: window, on: F.mainDisplay))
            #expect(SnapDropRules(config: config).frame(for: action, window: window, on: F.mainDisplay) == expected)
        }
    }

    @Test("Where the window is makes no difference, so the preview and the drop agree")
    func sameFrameWherever() {
        let rules = SnapDropRules(config: .default)
        let atDragStart = F.cascadeFrame(1, on: F.mainDisplay)
        // Let go hanging off the left edge, and half over the display beside.
        let droppedAt = [
            atDragStart.offsetBy(dx: -400, dy: 300),
            atDragStart.offsetBy(dx: 1600, dy: 0),
        ]
        for action in SnapZone.allCases.map(\.action) {
            let preview = rules.frame(for: action, window: atDragStart, on: F.mainDisplay)
            #expect(preview != nil)
            for frame in droppedAt {
                #expect(rules.frame(for: action, window: frame, on: F.mainDisplay) == preview)
            }
        }
    }

    @Test("Gaps that leave a display no room snap nothing")
    func noRoom() {
        let tiny = Display(
            id: DisplayID(rawValue: 9), name: "Tiny", frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            visibleFrame: CGRect(x: 0, y: 0, width: 300, height: 200), isPrimary: true)
        let config = RutaConfig(gaps: GapOptions(screenEdge: EdgeInsets(all: 150)))
        let window = CGRect(x: 10, y: 10, width: 100, height: 100)
        #expect(SnapDropRules(config: config).frame(for: .leftHalf, window: window, on: tiny) == nil)
    }
}
