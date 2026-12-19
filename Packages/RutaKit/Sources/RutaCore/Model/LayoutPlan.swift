import CoreGraphics

/// One window and the frame it should move to.
public struct Placement: Hashable, Sendable {
    /// The window to move.
    public let windowID: WindowID
    /// Target frame in global display coordinates.
    public let frame: CGRect

    /// Creates a placement of `windowID` at `frame`.
    public init(windowID: WindowID, frame: CGRect) {
        self.windowID = windowID
        self.frame = frame
    }
}

/// The output of every planner: where each window should go.
///
/// Planners are pure functions that produce a plan. Applying it is the job of
/// a ``WindowMoving`` adapter.
public struct LayoutPlan: Hashable, Sendable {
    /// The placements, in the order the planner produced them.
    public var placements: [Placement]

    /// Creates a plan from `placements`; an empty plan moves nothing.
    public init(_ placements: [Placement] = []) {
        self.placements = placements
    }

    /// Whether the plan moves no window.
    public var isEmpty: Bool { placements.isEmpty }
    /// Every window the plan moves, in placement order.
    public var windowIDs: [WindowID] { placements.map(\.windowID) }

    /// The target frame for `id`, if the plan moves that window.
    public func frame(for id: WindowID) -> CGRect? {
        placements.first { $0.windowID == id }?.frame
    }
}

/// Why a window could not be moved.
public enum WindowMoveFailure: Error, Hashable, Sendable {
    /// The window closed before Ruta could move it.
    case windowGone
    /// Accessibility permission is missing.
    case notPermitted
    /// The app didn't answer within the messaging timeout.
    case appUnresponsive
    /// The window doesn't allow its position or size to be changed.
    case notMovable
    /// Any other failure, with a description for the log.
    case other(String)
}

/// What actually happened when a plan was applied.
///
/// Apps can refuse a size (terminals resize in whole character cells, some
/// windows have a minimum size), so the actual frame can differ from the plan.
public struct ApplyReport: Hashable, Sendable {
    /// The result for one window.
    public enum Outcome: Hashable, Sendable {
        /// The window moved; `actualFrame` is where it ended up, which can differ from the plan.
        case placed(actualFrame: CGRect)
        /// The window could not be moved.
        case failed(WindowMoveFailure)
    }

    /// The outcome of each window the plan tried to move.
    public var outcomes: [WindowID: Outcome]

    /// Creates a report from per-window `outcomes`.
    public init(outcomes: [WindowID: Outcome] = [:]) {
        self.outcomes = outcomes
    }

    /// Actual frames of the windows that moved.
    public var actualFrames: [WindowID: CGRect] {
        outcomes.compactMapValues { outcome in
            if case .placed(let frame) = outcome { frame } else { nil }
        }
    }
}
