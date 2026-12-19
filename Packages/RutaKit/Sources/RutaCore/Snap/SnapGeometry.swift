import CoreGraphics

/// Rectangle calculations for snapping, built from ``AxisSegment`` one axis at a time.
///
/// These are static functions in a namespace, like ``CoordinateConversion``,
/// rather than `CGRect` methods: generic names such as `fitted(in:)` on a
/// type every module uses would be easy to collide with.
enum SnapGeometry {
    /// `rect` moved, and shrunk where it's too big, so that it lies inside `area`.
    ///
    /// A rectangle already inside `area` comes back unchanged.
    static func fit(_ rect: CGRect, in area: CGRect) -> CGRect {
        CGRect(
            horizontal: rect.horizontalSegment.fitted(in: area.horizontalSegment),
            vertical: rect.verticalSegment.fitted(in: area.verticalSegment)
        )
    }

    /// A rectangle the size of `rect` (shrunk to fit, if needed), centered in `area`.
    static func center(_ rect: CGRect, in area: CGRect) -> CGRect {
        CGRect(
            horizontal: rect.horizontalSegment.centered(in: area.horizontalSegment),
            vertical: rect.verticalSegment.centered(in: area.verticalSegment)
        )
    }

    /// `rect` carried from `source` to `destination`, keeping its position and
    /// size relative to the area, then fitted inside `destination`.
    ///
    /// A window covering the left half of one display covers the left half of
    /// the other. A window that stuck out of `source` would stick out of
    /// `destination` too, so the result is fitted to keep it fully visible.
    ///
    /// - Precondition: `source` is not empty.
    static func transfer(_ rect: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        let horizontal = rect.horizontalSegment.mapped(
            from: source.horizontalSegment, to: destination.horizontalSegment)
        let vertical = rect.verticalSegment.mapped(from: source.verticalSegment, to: destination.verticalSegment)
        return fit(CGRect(horizontal: horizontal, vertical: vertical), in: destination)
    }

    /// `rect` with each edge (`minX`, `maxX`, `minY`, `maxY`) rounded to the
    /// nearest whole point.
    ///
    /// Windows sit on whole points, and Accessibility rounds fractional frames
    /// in its own way. Rounding here, edge by edge, means neighboring windows
    /// keep exactly the gap between them: see ``AxisSegment/roundedToWholePoints()``.
    static func roundedToWholePoints(_ rect: CGRect) -> CGRect {
        CGRect(
            horizontal: rect.horizontalSegment.roundedToWholePoints(),
            vertical: rect.verticalSegment.roundedToWholePoints()
        )
    }

    /// The largest rectangle with whole-point edges inside `rect`: see
    /// ``AxisSegment/roundedInward()``.
    static func roundedInward(_ rect: CGRect) -> CGRect {
        CGRect(horizontal: rect.horizontalSegment.roundedInward(), vertical: rect.verticalSegment.roundedInward())
    }
}
