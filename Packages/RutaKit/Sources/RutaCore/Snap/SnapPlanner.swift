import CoreGraphics

// CONTRACT STUB. Wave 1's `core-snap` slice implements the bodies.
// The public signatures are the contract other slices build against.

/// Computes where a single window goes for a ``SnapAction``. Pure: no side effects.
public struct SnapPlanner: Sendable {
    public var gaps: GapOptions
    public var options: SnapOptions

    public init(gaps: GapOptions, options: SnapOptions) {
        self.gaps = gaps
        self.options = options
    }

    /// How many sizes pressing `action` repeatedly cycles through.
    /// 1 means the action doesn't cycle.
    public func variantCount(for action: SnapAction) -> Int {
        fatalError("Not implemented: wave1/core-snap")
    }

    /// The target frame for `action`.
    ///
    /// - Parameters:
    ///   - variant: Which size in the cycle, starting at 0. Wraps around.
    ///   - window: The window's current frame.
    ///   - layout: The connected displays. The window's display is the one
    ///     its frame overlaps most.
    /// - Returns: Nil when the action doesn't apply, for example
    ///   ``SnapAction/nextDisplay`` with one display.
    public func frame(for action: SnapAction, variant: Int, window: CGRect, layout: ScreenLayout) -> CGRect? {
        fatalError("Not implemented: wave1/core-snap")
    }
}
