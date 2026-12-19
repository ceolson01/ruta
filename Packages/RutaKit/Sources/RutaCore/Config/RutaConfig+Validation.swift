import CoreGraphics
import Foundation

extension RutaConfig {
    /// A copy with every value forced into a range the rest of Ruta can rely on.
    ///
    /// Decoding accepts any number, so a hand edit like `"maxColumns": 0` would
    /// otherwise reach the grid planner. Calling this after every load (and
    /// before every save from the settings UI) keeps that check in one place.
    ///
    /// - Numbers are clamped to ``Limits``.
    /// - Groups with an already-seen `id` are dropped, keeping the first.
    /// - Group names are trimmed; apps without a bundle identifier are dropped.
    public func validated() -> RutaConfig {
        var result = self
        result.gaps.inner = Limits.gap.clamp(gaps.inner)
        result.gaps.screenEdge = EdgeInsets(
            top: Limits.gap.clamp(gaps.screenEdge.top),
            left: Limits.gap.clamp(gaps.screenEdge.left),
            bottom: Limits.gap.clamp(gaps.screenEdge.bottom),
            right: Limits.gap.clamp(gaps.screenEdge.right)
        )
        result.grid.maxColumns = Limits.columns.clamp(grid.maxColumns)
        result.grid.maxRows = Limits.rows.clamp(grid.maxRows)
        result.grid.preferredCellAspect = Limits.cellAspect.clamp(grid.preferredCellAspect)
        result.grid.emptyCellPenalty = Limits.emptyCellPenalty.clamp(grid.emptyCellPenalty)
        result.snap.resizeStep = Limits.resizeStep.clamp(snap.resizeStep)

        var seenIDs = Set<UUID>()
        result.groups = groups.compactMap { group in
            guard seenIDs.insert(group.id).inserted else { return nil }
            var cleaned = group
            cleaned.name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
            cleaned.apps = group.apps.filter { !$0.bundleID.trimmingCharacters(in: .whitespaces).isEmpty }
            return cleaned
        }
        return result
    }

    /// The allowed range of each numeric setting. The settings UI uses the same
    /// ranges for its steppers and sliders, so the two never disagree.
    public enum Limits {
        public static let columns = 1...8
        public static let rows = 1...6
        public static let cellAspect = 0.25...4.0
        public static let emptyCellPenalty = 0.0...5.0
        public static let gap: ClosedRange<CGFloat> = 0...200
        public static let resizeStep: ClosedRange<CGFloat> = 1...500
    }
}

extension ClosedRange where Bound: Comparable {
    /// `value` moved to the nearest end of the range if it lies outside.
    fileprivate func clamp(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
