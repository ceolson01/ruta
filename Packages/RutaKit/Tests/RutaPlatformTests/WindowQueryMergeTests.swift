import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Merging per-app window reads")
struct WindowQueryMergeTests {
    typealias F = WindowFixtures

    /// Front to back: 3 (Terminal), 1 (Safari), 4 (Terminal), 2 (Safari).
    let stacking = OnScreenWindows(frontToBack: [F.id(3), F.id(1), F.id(4), F.id(2)])
    let frame = CGRect(x: 0, y: 0, width: 640, height: 480)

    @Test("Windows from every app are combined, front to back")
    func combinesFrontToBack() {
        let readings: [ApplicationWindows] = [
            .read(F.safari, windows: [F.window(1, frame: frame), F.window(2, frame: frame)], focusedWindowID: nil),
            .read(F.terminal, windows: [F.window(4, frame: frame), F.window(3, frame: frame)], focusedWindowID: nil),
        ]

        let snapshots = WindowQueryMerge.snapshots(from: readings, stackedBy: stacking)

        #expect(snapshots.map(\.id) == [F.id(3), F.id(1), F.id(4), F.id(2)])
        #expect(snapshots.map(\.app.pid) == [F.terminal.pid, F.safari.pid, F.terminal.pid, F.safari.pid])
    }

    @Test("Snapshots carry each window's title, frame and app")
    func carriesValues() {
        let window = F.window(1, title: "Inbox", frame: frame)
        let snapshots = WindowQueryMerge.snapshots(
            from: [.read(F.safari, windows: [window], focusedWindowID: nil)], stackedBy: stacking)
        let expected = WindowSnapshot(id: F.id(1), app: F.safari, title: "Inbox", frame: frame, isFocused: false)
        #expect(snapshots == [expected])
    }

    @Test("Only the frontmost app's focused window is marked focused")
    func marksFocus() {
        let readings: [ApplicationWindows] = [
            .read(F.safari, windows: [F.window(1), F.window(2)], focusedWindowID: F.id(2)),
            .read(F.terminal, windows: [F.window(3), F.window(4)], focusedWindowID: nil),
        ]

        let snapshots = WindowQueryMerge.snapshots(from: readings, stackedBy: stacking)

        #expect(snapshots.filter(\.isFocused).map(\.id) == [F.id(2)])
    }

    @Test("A focused window that isn't eligible leaves nothing marked")
    func focusedButIneligible() {
        let readings: [ApplicationWindows] = [
            .read(F.safari, windows: [F.window(1)], focusedWindowID: F.id(99))
        ]
        let snapshots = WindowQueryMerge.snapshots(from: readings, stackedBy: stacking)
        #expect(snapshots.allSatisfy { !$0.isFocused })
    }

    @Test(
        "An app that fails is skipped; the other apps' windows are still returned",
        arguments: [AXFailure.appUnresponsive, .elementGone, .other(code: -25200), .notTrusted]
    )
    func skipsFailedApp(failure: AXFailure) {
        let readings: [ApplicationWindows] = [
            .failed(F.notes, failure),
            .read(F.safari, windows: [F.window(1)], focusedWindowID: nil),
        ]
        let snapshots = WindowQueryMerge.snapshots(from: readings, stackedBy: stacking)
        #expect(snapshots.map(\.id) == [F.id(1)])
    }

    @Test("An app that refuses Ruta, with access allowed for some apps only, doesn't fail the query")
    func refusingAppIsSkipped() {
        // Before macOS 27.3 a refusal meant Ruta had no access at all. Now it
        // can mean only this app refuses, so the other apps still count.
        let readings: [ApplicationWindows] = [
            .read(F.safari, windows: [F.window(1)], focusedWindowID: nil),
            .failed(F.terminal, .notTrusted),
            .read(F.notes, windows: [F.window(2)], focusedWindowID: nil),
        ]
        let snapshots = WindowQueryMerge.snapshots(from: readings, stackedBy: stacking)
        #expect(snapshots.map(\.id) == [F.id(1), F.id(2)])
    }

    @Test("No apps, or apps without windows, give an empty list")
    func empty() {
        #expect(WindowQueryMerge.snapshots(from: [], stackedBy: stacking).isEmpty)
        let windowless: [ApplicationWindows] = [.read(F.notes, windows: [], focusedWindowID: nil)]
        #expect(WindowQueryMerge.snapshots(from: windowless, stackedBy: stacking).isEmpty)
    }
}
