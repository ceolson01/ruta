import CoreGraphics
import RutaCore

extension CoordinateConversion {
    /// Converts a point in global display coordinates to AppKit coordinates,
    /// for AppKit calls that take a screen point.
    ///
    /// The flip is its own inverse, so this applies the same formula as
    /// ``CoordinateConversion/globalPoint(fromAppKit:primaryDisplayHeight:)``;
    /// it's a separate function so that call sites say which way they
    /// convert, as the rectangle functions do.
    static func appKitPoint(fromGlobal point: CGPoint, primaryDisplayHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryDisplayHeight - point.y)
    }
}
