import CoreGraphics
import RutaCore

/// Sample layouts for the Tiling tab's preview: what the grid planner does
/// with 1 to 9 windows under the current settings.
///
/// It runs the real ``GridPlanner`` on made-up windows, so the preview can't
/// drift from what tiling actually does.
struct TilingSample {
    /// A 16:10 display, in points. Only the proportions matter for the
    /// preview, but real point sizes make the gap settings look right.
    static let displaySize = CGSize(width: 1440, height: 900)

    /// The sample display's orientation: landscape, as 16:10 is. The planner
    /// takes it from the display, not from the area left after the gaps,
    /// just as tiling a real display does.
    static let orientation = DisplayOrientation(displaySize: displaySize)

    /// One sample layout.
    struct Layout: Identifiable {
        /// How many windows it holds.
        let windowCount: Int
        /// Each window's frame inside ``TilingSample/displaySize``, in slot order.
        let frames: [CGRect]
        /// Which of ``frames`` belongs to the focused window.
        let focusedIndex: Int?

        var id: Int { windowCount }
    }

    /// The window counts shown.
    static let windowCounts = 1...9

    /// The layout for each of ``windowCounts``, in order.
    let layouts: [Layout]

    /// Plans every sample layout with `options` and `gaps`.
    init(options: GridOptions, gaps: GapOptions) {
        let planner = GridPlanner(options: options, innerGap: gaps.inner)
        let area = CGRect(origin: .zero, size: Self.displaySize).inset(by: gaps.screenEdge)
        layouts = Self.windowCounts.map { count in
            let windows = Self.sampleWindows(count: count)
            let plan = planner.plan(
                windows: windows, in: area, orientation: Self.orientation, variant: 0, appOrder: [])
            let frames = plan.layout.placements.map(\.frame)
            let focusedID = windows.first(where: \.isFocused)?.id
            return Layout(
                windowCount: count, frames: frames,
                focusedIndex: plan.layout.placements.firstIndex { $0.windowID == focusedID })
        }
    }

    /// `count` windows from two alternating apps, in a staircase so their
    /// reading order is their creation order. The second window is focused
    /// (the first when there's only one): that way the ordering setting
    /// visibly moves the focused window out of or into the first slot.
    private static func sampleWindows(count: Int) -> [WindowSnapshot] {
        let apps = [
            RunningApplication(pid: 1, bundleID: "sample.a", name: "A"),
            RunningApplication(pid: 2, bundleID: "sample.b", name: "B"),
        ]
        let focusedIndex = min(1, count - 1)
        return (0..<count).map { index in
            WindowSnapshot(
                id: WindowID(rawValue: UInt32(index + 1)), app: apps[index % apps.count], title: "",
                frame: CGRect(x: CGFloat(index) * 100, y: CGFloat(index) * 60, width: 400, height: 300),
                isFocused: index == focusedIndex)
        }
    }
}
