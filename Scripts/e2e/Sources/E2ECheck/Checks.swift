import Foundation

/// The end-to-end checks: each takes a dump taken after a command and returns
/// what's wrong with it, an empty array when nothing is.
///
/// They return problems as plain sentences rather than throwing, so a run can
/// show every difference in one go instead of stopping at the first.
public enum Checks {
    /// What a scenario knows about the desktop it runs on.
    public struct Context: Sendable {
        /// The bundle ID of the host app whose windows are being tiled.
        public let hostBundleID: String
        /// The display the windows are on.
        public let display: Dump.Display
        public let gaps: Gaps

        public init(hostBundleID: String, display: Dump.Display, gaps: Gaps) {
            self.hostBundleID = hostBundleID
            self.display = display
            self.gaps = gaps
        }

        /// Where tiled windows go: the visible frame less the screen-edge gaps.
        public var area: Rect { display.visibleFrame.inset(by: gaps) }
    }

    /// What a tile command should have produced.
    public struct GridExpectation: Sendable {
        public let command: String
        public let windowCount: Int
        /// The shape it must have. Nil accepts any, which a cycled press needs.
        public let shape: Dump.Shape?
        /// A shape it must not have: the one the previous press gave.
        public let differsFrom: Dump.Shape?
        /// 0 for a first press, 1 for the second.
        public let variant: Int

        public init(
            command: String = "tile-app", windowCount: Int, shape: Dump.Shape? = nil,
            differsFrom: Dump.Shape? = nil, variant: Int
        ) {
            self.command = command
            self.windowCount = windowCount
            self.shape = shape
            self.differsFrom = differsFrom
            self.variant = variant
        }
    }

    // MARK: Preconditions

    /// Why the harness can't run against this dump, or nil when it can.
    public static func preflight(_ dump: Dump) -> String? {
        switch dump.accessibility {
        case "allApps": nil
        case "none": "Ruta Dev has no Accessibility access. Allow it in System Settings, then run this again."
        default:
            "Ruta Dev has Accessibility for some apps only (\(dump.accessibility)). Allow it for all, then run this again."
        }
    }

    // MARK: Layouts

    /// Checks a tile command's result against the smart grid.
    public static func grid(_ dump: Dump, expecting expectation: GridExpectation, in context: Context) -> [String] {
        var problems = commandProblems(dump, command: expectation.command)
        let windows = dump.windows(ownedBy: context.hostBundleID)
        if windows.count != expectation.windowCount {
            problems.append("Ruta sees \(windows.count) host windows, expected \(expectation.windowCount).")
        }
        guard let layout = dump.lastLayout, layout.command == expectation.command, let shape = layout.shape else {
            return problems + ["Ruta didn't report a grid layout for \(expectation.command)."]
        }
        if let wanted = expectation.shape, shape != wanted {
            problems.append("Grid is \(shape), expected \(wanted).")
        }
        if let previous = expectation.differsFrom, shape == previous {
            problems.append("Grid is still \(shape): the second press didn't change the shape.")
        }
        if layout.variant != expectation.variant {
            problems.append("Variant is \(layout.variant), expected \(expectation.variant).")
        }
        for placement in layout.placements {
            if let failure = placement.failure {
                problems.append("Window \(placement.windowID) didn't move: \(failure).")
            }
        }
        problems += invariants(of: windows, in: context.area)

        guard
            let expected = ExpectedLayout.grid(
                shape: shape, windowCount: windows.count, in: context.area, innerGap: context.gaps.inner)
        else {
            return problems + ["Can't predict a \(shape) grid for \(windows.count) windows."]
        }
        problems += cellProblems(windows.map(\.frame), expected: expected.cells)
        if let large = expected.focusedCell {
            if let focused = windows.first(where: { $0.id == dump.focusedWindowID }) {
                if !focused.frame.isClose(to: large) {
                    problems.append("Focused window is \(focused.frame), expected the larger slot \(large).")
                }
            } else {
                problems.append("No host window is focused, so the larger slot can't be checked.")
            }
        }
        return problems
    }

    /// Checks that the focused window sits in the left half, gaps included.
    public static func leftHalf(_ dump: Dump, in context: Context) -> [String] {
        var problems = commandProblems(dump, command: "snap-left-half")
        guard let focused = dump.windows(ownedBy: context.hostBundleID).first(where: { $0.id == dump.focusedWindowID })
        else {
            return problems + ["No host window is focused."]
        }
        let expected = ExpectedLayout.leftHalf(in: context.area, innerGap: context.gaps.inner)
        if !focused.frame.isClose(to: expected) {
            problems.append("Focused window is \(focused.frame), expected the left half \(expected).")
        }
        return problems
    }

    /// Checks that every window in `expected` is back at its frame, and that
    /// the command that put it there applied.
    public static func frames(
        _ dump: Dump, restoredTo expected: [Int: Rect], after command: String, hostBundleID: String
    ) -> [String] {
        var problems = commandProblems(dump, command: command)
        let actual = Dictionary(
            uniqueKeysWithValues: dump.windows(ownedBy: hostBundleID).map { ($0.id, $0.frame) })
        for (id, frame) in expected.sorted(by: { $0.key < $1.key }) {
            guard let now = actual[id] else {
                problems.append("Window \(id) is gone.")
                continue
            }
            if !now.isClose(to: frame) {
                problems.append("Window \(id) is \(now), expected \(frame).")
            }
        }
        return problems
    }

    /// The frames of `hostBundleID`'s windows by ID: a layout to restore later.
    public static func hostFrames(in dump: Dump, ownedBy hostBundleID: String) -> [Int: Rect] {
        Dictionary(uniqueKeysWithValues: dump.windows(ownedBy: hostBundleID).map { ($0.id, $0.frame) })
    }

    // MARK: Pieces

    /// The last command must be `command`, and it must have applied.
    private static func commandProblems(_ dump: Dump, command: String) -> [String] {
        guard let last = dump.lastCommand else { return ["Ruta reports no command."] }
        guard last.command == command else {
            return ["Ruta's last command is \(last.command), expected \(command)."]
        }
        guard last.outcome == "applied" else {
            return ["\(command) didn't apply: \(last.outcome), \(last.summary)"]
        }
        return []
    }

    /// Whatever the layout, windows stay on screen and don't cover each other.
    private static func invariants(of windows: [Dump.Window], in area: Rect) -> [String] {
        var problems: [String] = []
        for window in windows where !area.contains(window.frame) {
            problems.append("\(window.title) \(window.frame) sticks out of \(area).")
        }
        for (index, first) in windows.enumerated() {
            for second in windows[(index + 1)...] where first.frame.overlaps(second.frame) {
                problems.append("\(first.title) \(first.frame) overlaps \(second.title) \(second.frame).")
            }
        }
        return problems
    }

    /// Pairs every expected cell with a distinct window frame, and names the
    /// ones left without a partner on either side.
    private static func cellProblems(_ frames: [Rect], expected: [Rect]) -> [String] {
        var unmatched = frames
        var missing: [Rect] = []
        for cell in expected {
            if let index = unmatched.firstIndex(where: { $0.isClose(to: cell) }) {
                unmatched.remove(at: index)
            } else {
                missing.append(cell)
            }
        }
        return missing.map { "No window is at the expected cell \($0)." }
            + unmatched.map { "A window at \($0) isn't in any expected cell." }
    }
}
