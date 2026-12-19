import CoreGraphics

/// One window and the frame it should move to.
public struct Placement: Hashable, Sendable {
    public let windowID: WindowID
    /// Target frame in global display coordinates.
    public let frame: CGRect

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
    public var placements: [Placement]

    public init(_ placements: [Placement] = []) {
        self.placements = placements
    }

    public var isEmpty: Bool { placements.isEmpty }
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
    case other(String)
}

/// What actually happened when a plan was applied.
///
/// Apps can refuse a size (terminals resize in whole character cells, some
/// windows have a minimum size), so the actual frame can differ from the plan.
public struct ApplyReport: Hashable, Sendable {
    public enum Outcome: Hashable, Sendable {
        case placed(actualFrame: CGRect)
        case failed(WindowMoveFailure)
    }

    public var outcomes: [WindowID: Outcome]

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
