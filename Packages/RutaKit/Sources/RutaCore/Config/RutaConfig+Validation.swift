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
    /// - Group names are trimmed. App bundle identifiers, in groups and in
    ///   ``ignoredBundleIDs``, are trimmed and empty ones dropped.
    /// - ``ignoredBundleIDs`` keeps only the first of any duplicates.
    public func validated() -> RutaConfig {
        var result = self
        result.gaps = gaps.validated()
        result.grid = grid.validated()
        result.snap = snap.validated()

        var seenGroupIDs = Set<UUID>()
        result.groups = groups.compactMap { group in
            guard seenGroupIDs.insert(group.id).inserted else { return nil }
            var cleaned = group
            cleaned.name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
            cleaned.apps = group.apps.compactMap { app in
                Self.cleanedBundleID(app.bundleID).map { AppIdentity(bundleID: $0, name: app.name) }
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
        public static let columns = 1...8
        public static let rows = 1...6
        public static let cellAspect = 0.25...4.0
        public static let emptyCellPenalty = 0.0...5.0
        public static let gap: ClosedRange<CGFloat> = 0...200
        public static let resizeStep: ClosedRange<CGFloat> = 1...500
    }
}
