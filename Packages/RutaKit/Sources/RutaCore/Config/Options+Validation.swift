import CoreGraphics

// Validation for each group of options: the one place that decides what a
// usable value is. `RutaConfig.validated()` composes these, and the planners
// apply them to whatever options they're given, so the rules can't drift
// apart between the config file, the settings UI and the planners.
//
// Each number is clamped into its range in `RutaConfig.Limits`. A number that
// isn't finite (NaN or infinity) gets its default instead: it isn't a value
// anyone chose, so there's no "nearest" allowed value to move it to.

extension GapOptions {
    /// A copy with every gap clamped into ``RutaConfig/Limits/gap``, and
    /// every gap that isn't a finite number set to its default.
    public func validated() -> GapOptions {
        let defaults = GapOptions().screenEdge
        return GapOptions(
            inner: Self.validatedInnerGap(inner),
            screenEdge: EdgeInsets(
                top: RutaConfig.Limits.gap.clamp(screenEdge.top, orIfNotFinite: defaults.top),
                left: RutaConfig.Limits.gap.clamp(screenEdge.left, orIfNotFinite: defaults.left),
                bottom: RutaConfig.Limits.gap.clamp(screenEdge.bottom, orIfNotFinite: defaults.bottom),
                right: RutaConfig.Limits.gap.clamp(screenEdge.right, orIfNotFinite: defaults.right)
            )
        )
    }

    /// `gap` validated the way ``validated()`` validates ``inner``, for
    /// ``GridPlanner``, which takes the inner gap on its own.
    static func validatedInnerGap(_ gap: CGFloat) -> CGFloat {
        RutaConfig.Limits.gap.clamp(gap, orIfNotFinite: GapOptions().inner)
    }
}

extension GridOptions {
    /// A copy with the limits clamped into ``RutaConfig/Limits/columns`` and
    /// ``RutaConfig/Limits/rows``, and the scoring weights into
    /// ``RutaConfig/Limits/cellAspect`` and ``RutaConfig/Limits/emptyCellPenalty``.
    /// A weight that isn't a finite number gets its default.
    public func validated() -> GridOptions {
        let defaults = GridOptions()
        var result = self
        result.maxColumns = RutaConfig.Limits.columns.clamp(maxColumns)
        result.maxRows = RutaConfig.Limits.rows.clamp(maxRows)
        result.preferredCellAspect = RutaConfig.Limits.cellAspect.clamp(
            preferredCellAspect, orIfNotFinite: defaults.preferredCellAspect)
        result.emptyCellPenalty = RutaConfig.Limits.emptyCellPenalty.clamp(
            emptyCellPenalty, orIfNotFinite: defaults.emptyCellPenalty)
        return result
    }
}

extension SnapOptions {
    /// A copy with ``resizeStep`` clamped into ``RutaConfig/Limits/resizeStep``,
    /// or set to its default when it isn't a finite number.
    public func validated() -> SnapOptions {
        var result = self
        result.resizeStep = RutaConfig.Limits.resizeStep.clamp(resizeStep, orIfNotFinite: SnapOptions().resizeStep)
        return result
    }
}

extension ClosedRange {
    /// `value` moved to the nearest end of the range if it lies outside.
    fileprivate func clamp(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}

extension ClosedRange where Bound: FloatingPoint {
    /// `value` moved to the nearest end of the range if it lies outside, or
    /// `fallback` when it isn't a finite number.
    ///
    /// Comparisons with NaN are always false, so without the check
    /// `min(max(.nan, lower), upper)` would return whichever argument the
    /// comparison happened to favor, not a value in the range.
    fileprivate func clamp(_ value: Bound, orIfNotFinite fallback: Bound) -> Bound {
        value.isFinite ? clamp(value) : fallback
    }
}
