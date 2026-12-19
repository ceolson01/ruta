import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Grid window ordering")
struct GridWindowOrderingTests {
    typealias Fixtures = GridFixtures

    func frame(x: CGFloat, y: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: 600, height: 400)
    }

    func ordering(
        _ policy: WindowOrderingPolicy, _ strategy: UnevenStrategy = .uniform, appOrder: [String] = []
    ) -> WindowOrdering {
        WindowOrdering(options: GridOptions(unevenStrategy: strategy, ordering: policy), appOrder: appOrder)
    }

    /// The same windows in several different input orders.
    func permutations(of windows: [WindowSnapshot]) -> [[WindowSnapshot]] {
        let rotations = windows.indices.map { Array(windows[$0...] + windows[..<$0]) }
        return rotations + rotations.map { $0.reversed() }
    }

    // MARK: - Reading order

    @Test("Reading order goes along each row, then down to the next")
    func readingOrder() {
        let windows = [
            Fixtures.window(4, at: frame(x: 700, y: 500)),
            Fixtures.window(1, at: frame(x: 0, y: 0)),
            Fixtures.window(3, at: frame(x: 0, y: 500)),
            Fixtures.window(2, at: frame(x: 700, y: 0)),
        ]
        #expect(Fixtures.ids(ReadingOrder.sorted(windows)) == [1, 2, 3, 4])
    }

    @Test("Tops within the tolerance share a row, so left comes before right")
    func rowTolerance() {
        let higherOnTheRight = Fixtures.window(1, at: frame(x: 700, y: 0))
        let slightlyLowerOnTheLeft = Fixtures.window(2, at: frame(x: 0, y: ReadingOrder.rowTolerance))
        #expect(Fixtures.ids(ReadingOrder.sorted([higherOnTheRight, slightlyLowerOnTheLeft])) == [2, 1])

        let clearlyLowerOnTheLeft = Fixtures.window(2, at: frame(x: 0, y: ReadingOrder.rowTolerance + 1))
        #expect(Fixtures.ids(ReadingOrder.sorted([higherOnTheRight, clearlyLowerOnTheLeft])) == [1, 2])
    }

    @Test("Rows are anchored at their top window, so a staircase doesn't become one long row")
    func anchoredRows() {
        let windows = [
            Fixtures.window(1, at: frame(x: 200, y: 0)),
            Fixtures.window(2, at: frame(x: 400, y: 30)),
            // Within the tolerance of window 2, but not of window 1, the row's anchor.
            Fixtures.window(3, at: frame(x: 0, y: 60)),
        ]
        #expect(Fixtures.ids(ReadingOrder.sorted(windows)) == [1, 2, 3])
    }

    @Test("Windows at the same place are ordered by window ID")
    func idTiebreak() {
        let windows = [7, 3, 5].map { Fixtures.window($0, at: frame(x: 100, y: 100)) }
        #expect(Fixtures.ids(ReadingOrder.sorted(windows)) == [3, 5, 7])
    }

    @Test(
        "The order never depends on the order the system listed the windows in",
        arguments: WindowOrderingPolicy.allCases)
    func inputOrderIndependence(policy: WindowOrderingPolicy) {
        let windows = [
            Fixtures.window(1, Fixtures.chrome, at: frame(x: 0, y: 0)),
            Fixtures.window(2, Fixtures.terminal, at: frame(x: 700, y: 10), focused: true),
            Fixtures.window(3, Fixtures.chrome, at: frame(x: 0, y: 500)),
            Fixtures.window(4, Fixtures.notes, at: frame(x: 700, y: 500)),
            Fixtures.window(5, Fixtures.terminal, at: frame(x: 100, y: 100)),
        ]
        let expected = Fixtures.ids(ordering(policy).ordered(windows))
        for input in permutations(of: windows) {
            #expect(Fixtures.ids(ordering(policy).ordered(input)) == expected)
        }
    }

    // MARK: - Focused first, then by app

    /// Chrome top left, Terminal (focused) top right, Chrome and Terminal
    /// again below, Notes bottom right.
    let mixed = [
        GridFixtures.window(1, GridFixtures.chrome, at: CGRect(x: 0, y: 0, width: 600, height: 400)),
        GridFixtures.window(2, GridFixtures.terminal, at: CGRect(x: 700, y: 0, width: 600, height: 400), focused: true),
        GridFixtures.window(3, GridFixtures.terminal, at: CGRect(x: 0, y: 500, width: 600, height: 400)),
        GridFixtures.window(4, GridFixtures.chrome, at: CGRect(x: 700, y: 500, width: 600, height: 400)),
        GridFixtures.window(5, GridFixtures.notes, at: CGRect(x: 1400, y: 500, width: 600, height: 400)),
    ]

    @Test("The focused window comes first, then apps in order of first appearance")
    func focusedFirstThenApp() {
        // Chrome appears first (window 1), then Terminal, then Notes.
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(mixed)) == [2, 1, 4, 3, 5])
    }

    @Test("Listed apps come first, in the listed order; the rest follow by first appearance")
    func appOrder() {
        let order = ordering(.focusedFirstThenApp, appOrder: ["com.apple.Notes", "com.apple.Terminal"])
        #expect(Fixtures.ids(order.ordered(mixed)) == [2, 5, 3, 1, 4])
    }

    @Test("Listed apps without windows, and repeated entries, change nothing")
    func appOrderNoise() {
        let order = ordering(
            .focusedFirstThenApp,
            appOrder: ["com.example.NotRunning", "com.apple.Notes", "com.apple.Notes", "com.apple.Terminal"])
        #expect(Fixtures.ids(order.ordered(mixed)) == [2, 5, 3, 1, 4])
    }

    @Test("The focused window counts toward its app's first appearance")
    func focusedAppAppearsWhereFocusedWindowIs() {
        let windows = [
            Fixtures.window(1, Fixtures.terminal, at: frame(x: 0, y: 0), focused: true),
            Fixtures.window(2, Fixtures.chrome, at: frame(x: 700, y: 0)),
            Fixtures.window(3, Fixtures.terminal, at: frame(x: 0, y: 500)),
        ]
        // Terminal appears first, so its other window comes before Chrome's.
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(windows)) == [1, 3, 2])
    }

    @Test("Without a focused window, windows are simply grouped by app")
    func noFocusedWindow() {
        let unfocused = mixed.map { Fixtures.window($0.id.rawValue, $0.app, at: $0.frame) }
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(unfocused)) == [1, 4, 2, 3, 5])
    }

    @Test("Two running copies of one app are grouped as one app")
    func sameBundleDifferentProcess() {
        let secondTerminal = RunningApplication(pid: 999, bundleID: "com.apple.Terminal", name: "Terminal")
        let windows = [
            Fixtures.window(1, Fixtures.terminal, at: frame(x: 0, y: 0)),
            Fixtures.window(2, Fixtures.chrome, at: frame(x: 700, y: 0)),
            Fixtures.window(3, secondTerminal, at: frame(x: 0, y: 500)),
        ]
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(windows)) == [1, 3, 2])
    }

    @Test("Apps without a bundle identifier are grouped by process")
    func appsWithoutBundle() {
        let toolA = RunningApplication(pid: 7, bundleID: nil, name: "tool")
        let toolB = RunningApplication(pid: 8, bundleID: nil, name: "tool")
        let windows = [
            Fixtures.window(1, toolA, at: frame(x: 0, y: 0)),
            Fixtures.window(2, toolB, at: frame(x: 700, y: 0)),
            Fixtures.window(3, toolA, at: frame(x: 0, y: 500)),
        ]
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(windows)) == [1, 3, 2])
    }

    @Test("If several windows claim focus, the first in reading order goes first")
    func severalFocused() {
        let windows = [
            Fixtures.window(1, at: frame(x: 700, y: 0), focused: true),
            Fixtures.window(2, at: frame(x: 0, y: 0), focused: true),
        ]
        #expect(Fixtures.ids(ordering(.focusedFirstThenApp).ordered(windows)) == [2, 1])
    }

    // MARK: - Reading-order policy

    @Test("Reading order keeps the focused window in its place when slots are all alike")
    func readingOrderPolicy() {
        #expect(Fixtures.ids(ordering(.readingOrder, .uniform).ordered(mixed)) == [1, 2, 3, 4, 5])
        #expect(Fixtures.ids(ordering(.readingOrder, .stretchLastRow).ordered(mixed)) == [1, 2, 3, 4, 5])
    }

    @Test("Under focused larger, the focused window takes slot 0 even in reading order")
    func focusedLargerPinsFocus() {
        #expect(Fixtures.ids(ordering(.readingOrder, .focusedLarger).ordered(mixed)) == [2, 1, 3, 4, 5])
    }
}
