import CoreGraphics

@testable import RutaCore

/// Shared fixtures and checks for the grid tests.
///
/// Everything lives in one namespace, rather than in extensions on `CGRect`
/// or `Array`, so it can't clash with helpers other test files add to the
/// same test target.
enum GridFixtures {
    static let terminal = RunningApplication(pid: 101, bundleID: "com.apple.Terminal", name: "Terminal")
    static let chrome = RunningApplication(pid: 202, bundleID: "com.google.Chrome", name: "Chrome")
    static let notes = RunningApplication(pid: 303, bundleID: "com.apple.Notes", name: "Notes")

    /// 8 points between windows and at every screen edge. Ruta's defaults are
    /// no gaps, so tests of the gap math ask for these instead.
    static let eightPointGaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 8))

    /// A display as the grid tests tile it: the usable area, and the
    /// display's orientation, which decides the grid's limits.
    ///
    /// Ruta takes the orientation from a display's full frame, never from the
    /// usable area (``DisplayOrientation/init(of:)``), so each fixture names
    /// it rather than reading it off the area. On these displays the two
    /// agree: the area is the whole display minus the default screen-edge
    /// gaps. (A real visible frame also loses the menu bar; the golden tables
    /// leave it out to stay simple.)
    struct TestDisplay: Sendable {
        /// Where the windows go.
        let area: CGRect
        /// Which way the display faces.
        let orientation: DisplayOrientation

        /// A `width`×`height` display at the origin facing `orientation`,
        /// minus the default screen-edge gaps.
        init(width: CGFloat, height: CGFloat, orientation: DisplayOrientation) {
            area = GridFixtures.usableArea(width: width, height: height)
            self.orientation = orientation
        }
    }

    /// A large display, 3360×1890, as a fresh install tiles it.
    static let largeDisplay = TestDisplay(width: 3360, height: 1890, orientation: .landscape)
    /// A 14" MacBook Pro's 1512×982.
    static let laptop = TestDisplay(width: 1512, height: 982, orientation: .landscape)
    /// A 27-inch 2560×1440 display turned on its side, 1440×2560: portrait,
    /// so the grid limits swap.
    static let portraitDisplay = TestDisplay(width: 1440, height: 2560, orientation: .portrait)
    /// A near-square 16:18 display, 2560×2880 (the shape of two 16:9 screens
    /// stacked). Slightly taller than wide, so it is portrait and the limits
    /// swap.
    static let nearSquareDisplay = TestDisplay(width: 2560, height: 2880, orientation: .portrait)

    /// A `width`×`height` display at the origin minus the screen-edge part
    /// of `gaps`, the defaults unless given.
    static func usableArea(width: CGFloat, height: CGFloat, gaps: GapOptions = GapOptions()) -> CGRect {
        CGRect(x: 0, y: 0, width: width, height: height).inset(by: gaps.screenEdge)
    }

    /// A planner with the default options and the default inner gap, as a
    /// fresh install has, after `configure` changes any options.
    static func defaultPlanner(_ configure: (inout GridOptions) -> Void = { _ in }) -> GridPlanner {
        var options = GridOptions()
        configure(&options)
        return GridPlanner(options: options, innerGap: GapOptions().inner)
    }

    static func window(
        _ id: UInt32,
        _ app: RunningApplication = terminal,
        at frame: CGRect = CGRect(x: 0, y: 0, width: 800, height: 600),
        focused: Bool = false
    ) -> WindowSnapshot {
        WindowSnapshot(id: WindowID(rawValue: id), app: app, title: "Window \(id)", frame: frame, isFocused: focused)
    }

    /// `count` cascaded Terminal windows with IDs 1...count; the first is focused.
    static func cascadedWindows(_ count: Int) -> [WindowSnapshot] {
        (0..<count).map { index in
            let offset = CGFloat(index) * 22
            return window(
                UInt32(index + 1), at: CGRect(x: 100 + offset, y: 100 + offset, width: 800, height: 600),
                focused: index == 0)
        }
    }

    static func ids(_ windows: [WindowSnapshot]) -> [UInt32] {
        windows.map(\.id.rawValue)
    }

    // MARK: - Geometry checks

    static func hasWholePointEdges(_ rect: CGRect) -> Bool {
        [rect.minX, rect.minY, rect.maxX, rect.maxY].allSatisfy { $0 == $0.rounded() }
    }

    /// How far apart two frames are along one axis; negative when they overlap on it.
    static func separation(_ a: ClosedRange<CGFloat>, _ b: ClosedRange<CGFloat>) -> CGFloat {
        max(b.lowerBound - a.upperBound, a.lowerBound - b.upperBound)
    }

    /// Whether every pair of frames is at least `gap` apart: horizontally if
    /// their rows overlap, vertically if their columns overlap. With a gap of
    /// 0 this is the same as "no two frames overlap".
    static func areSeparated(_ frames: [CGRect], by gap: CGFloat) -> Bool {
        for (i, a) in frames.enumerated() {
            for b in frames[(i + 1)...] {
                let dx = separation(a.minX...a.maxX, b.minX...b.maxX)
                let dy = separation(a.minY...a.maxY, b.minY...b.maxY)
                // Frames that are apart on either axis by at least the gap are fine.
                if dx < gap && dy < gap {
                    return false
                }
            }
        }
        return true
    }

    static func totalArea(_ frames: [CGRect]) -> CGFloat {
        frames.reduce(0) { $0 + $1.width * $1.height }
    }

    // MARK: - Sketches

    /// An ASCII picture of `frames` inside `area`, each labeled with its slot
    /// number. The golden-table document uses the same pictures.
    ///
    /// Each frame is grown by half a gap on every side first, so that
    /// neighbors share a border line instead of drawing two.
    static func sketch(_ frames: [CGRect], in area: CGRect, gap: CGFloat, width: Int = 41, height: Int = 12) -> String {
        let outer = area.insetBy(dx: -gap / 2, dy: -gap / 2)
        func column(_ x: CGFloat) -> Int { Int(((x - outer.minX) / outer.width * CGFloat(width - 1)).rounded()) }
        func line(_ y: CGFloat) -> Int { Int(((y - outer.minY) / outer.height * CGFloat(height - 1)).rounded()) }

        var canvas = Array(repeating: Array(repeating: Character(" "), count: width), count: height)
        for (slot, frame) in frames.enumerated() {
            let box = frame.insetBy(dx: -gap / 2, dy: -gap / 2)
            let (left, right, top, bottom) = (column(box.minX), column(box.maxX), line(box.minY), line(box.maxY))
            for x in left...right {
                canvas[top][x] = "-"
                canvas[bottom][x] = "-"
            }
            for y in top...bottom {
                canvas[y][left] = "|"
                canvas[y][right] = "|"
            }
            for (x, y) in [(left, top), (right, top), (left, bottom), (right, bottom)] {
                canvas[y][x] = "+"
            }
            let label = Array(String(slot))
            let labelStart = (left + right + 1 - label.count) / 2
            for (offset, character) in label.enumerated() {
                canvas[(top + bottom) / 2][labelStart + offset] = character
            }
        }
        return canvas.map { String($0) }.joined(separator: "\n")
    }
}
