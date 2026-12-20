import CoreGraphics
import Foundation

extension RutaConfig {
    /// A copy with every value forced into a range the rest of Ruta can rely on.
    ///
    /// Decoding accepts any number, so a hand edit like `"maxColumns": 0` would
    /// otherwise reach the grid planner. Calling this after every load (and
    /// before every save from the settings UI) keeps the file itself clean.
    ///
    /// - Gaps, grid and snap options go through their own `validated()`
    ///   (``GapOptions/validated()``, ``GridOptions/validated()``,
    ///   ``SnapOptions/validated()``): numbers are clamped to ``Limits``, and
    ///   numbers that aren't finite get their defaults. The planners apply the
    ///   same methods, so the rules exist in one place only.
    /// - Groups with an already-seen `id` are dropped, keeping the first.
    /// - Group names are trimmed (``AppGroup/cleanedName(_:)``). App bundle
    ///   identifiers, in groups and in ``ignoredBundleIDs``, are trimmed and
    ///   empty ones dropped.
    /// - Each group, and ``ignoredBundleIDs``, keeps only the first of any
    ///   repeated bundle identifier. Settings never adds an app twice
    ///   (``AppGroup/addApps(_:)``), but a hand edit can, and a group listing
    ///   an app twice would show it twice in the editor, where selecting or
    ///   removing one row acts on both.
    public func validated() -> RutaConfig {
        var result = self
        result.gaps = gaps.validated()
        result.grid = grid.validated()
        result.snap = snap.validated()

        var seenGroupIDs = Set<UUID>()
        result.groups = groups.compactMap { group in
            guard seenGroupIDs.insert(group.id).inserted else { return nil }
            var cleaned = group
            cleaned.name = AppGroup.cleanedName(group.name)
            var seenBundleIDs = Set<String>()
            cleaned.apps = group.apps.compactMap { app in
                guard let bundleID = Self.cleanedBundleID(app.bundleID),
                    seenBundleIDs.insert(bundleID).inserted
                else { return nil }
                return AppIdentity(bundleID: bundleID, name: app.name)
            }
            return cleaned
        }

        var seenBundleIDs = Set<String>()
        result.ignoredBundleIDs = ignoredBundleIDs.compactMap(Self.cleanedBundleID).filter { bundleID in
            seenBundleIDs.insert(bundleID).inserted
        }
        return result
    }

    /// `bundleID` without surrounding whitespace, or nil when nothing is left.
    ///
    /// A hand-edited file can easily pick up a stray space, and
    /// `" com.apple.Terminal"` would never match the app it means.
    private static func cleanedBundleID(_ bundleID: String) -> String? {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The allowed range of each numeric setting. The settings UI uses the same
    /// ranges for its steppers and sliders, so the two never disagree.
    public enum Limits {
        /// ``GridOptions/maxColumns``, the limit along a display's long side
        /// (rows on a portrait display). 8 columns on the 3360-point-wide
        /// display are already about 410 points wide, near many apps'
        /// minimum width; more would only squeeze windows further.
        public static let columns = 1...8
        /// ``GridOptions/maxRows``, the limit along a display's short side
        /// (columns on a portrait display). 6 rows on a 1890-point-tall
        /// display are already about 300 points tall; more would leave
        /// little below each window's toolbar.
        public static let rows = 1...6
        /// ``GridOptions/preferredCellAspect``, as width ÷ height. A cell 4
        /// times wider than tall, or taller than wide, is already a sliver;
        /// aiming past that would only favor worse ones.
        public static let cellAspect = 0.25...4.0
        /// ``GridOptions/emptyCellPenalty``. 0 ignores empty cells entirely.
        /// At 5, one empty cell costs as much as cells about 150 times too
        /// wide or tall, so the shape with the fewest empty cells wins in
        /// practice and higher values would change nothing.
        public static let emptyCellPenalty = 0.0...5.0
        /// Each of ``GapOptions/inner`` and the four ``GapOptions/screenEdge``
        /// insets, in points. A negative gap would overlap windows; 200 points
        /// on two edges already takes two-fifths of a laptop screen's height.
        public static let gap: ClosedRange<CGFloat> = 0...200
        /// ``SnapOptions/resizeStep``, in points per edge. At least 1, so
        /// "larger" and "smaller" always move something; at most 500, which
        /// already grows a floating window by 1000 points per press.
        public static let resizeStep: ClosedRange<CGFloat> = 1...500
    }
}
