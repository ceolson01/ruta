import CoreGraphics

/// Converts between the two coordinate systems macOS uses for screens.
///
/// - **Global display coordinates** (what Ruta uses everywhere): the origin is
///   the top-left corner of the primary display and y grows *downward*.
///   Accessibility and Quartz (`CGWindowList`, `CGDisplayBounds`) use this system.
/// - **AppKit coordinates** (`NSScreen.frame`, `NSWindow.frame`): the origin is
///   the *bottom*-left corner of the primary display and y grows *upward*.
///
/// The x axis is the same in both, so only y changes. RutaPlatform converts at
/// the boundary, so RutaCore and RutaFeatures only ever see global display
/// coordinates.
public enum CoordinateConversion {
    /// Converts an AppKit rectangle to global display coordinates.
    ///
    /// - Parameter primaryDisplayHeight: The height of the primary display,
    ///   `NSScreen.screens[0].frame.height`.
    public static func globalRect(fromAppKit rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryDisplayHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Converts a rectangle in global display coordinates to AppKit coordinates.
    ///
    /// The flip is its own inverse, so this applies the same formula; it is a
    /// separate function so that call sites say which way they convert.
    public static func appKitRect(fromGlobal rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryDisplayHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Converts an AppKit point (for example `NSEvent.mouseLocation`) to global display coordinates.
    public static func globalPoint(fromAppKit point: CGPoint, primaryDisplayHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryDisplayHeight - point.y)
    }

    /// Converts a point in global display coordinates to AppKit coordinates,
    /// for AppKit calls that take a screen point.
    ///
    /// The flip is its own inverse, so this is the same formula as
    /// ``globalPoint(fromAppKit:primaryDisplayHeight:)``. It's a separate
    /// function so each call site says which way it converts, as the
    /// rectangle functions do.
    public static func appKitPoint(fromGlobal point: CGPoint, primaryDisplayHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryDisplayHeight - point.y)
    }
}
