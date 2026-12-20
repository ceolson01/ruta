import AppKit

/// The sizes every action diagram shares, in points.
///
/// One set of numbers for every diagram is what makes them read as one
/// family: the same screen, the same line, the same space around a window.
enum DiagramMetrics {
    /// The whole image, which is the screen's outer edge. Close to a native
    /// menu icon: the SF Symbol `rectangle` is 18 × 14 pt in a menu.
    static let size = CGSize(width: 20, height: 14)
    /// The width of every outline: the screen's, and a hollow window's.
    static let lineWidth: CGFloat = 1
    /// The space between the screen's outline and the windows inside it, so
    /// a window reads as a window on the screen rather than part of the frame.
    static let inset: CGFloat = 1
    /// The space between neighbouring windows in a tiled grid.
    static let tileGap: CGFloat = 1
    /// The screen's outer corner radius.
    static let screenCornerRadius: CGFloat = 3
    /// A window's corner radius.
    static let windowCornerRadius: CGFloat = 1

    /// The whole screen, outline included.
    static var screen: CGRect { CGRect(origin: .zero, size: size) }

    /// Where windows go: inside the screen's outline and the inset.
    static var windowArea: CGRect { screen.insetBy(dx: lineWidth + inset, dy: lineWidth + inset) }
}

/// One diagram being drawn at one scale.
///
/// Callers work in points, in a space whose origin is the top-left corner
/// and whose y grows downward, like Ruta's display coordinates, so a region
/// from RutaCore can be drawn as it is. The canvas moves every edge to the
/// nearest whole device pixel before filling: a 1-point line then covers
/// exactly one row of pixels at 1x and two at 2x, rather than smearing across
/// three, which is what keeps a 14-point drawing crisp.
///
/// Everything is drawn in black. The image is a template, so only its
/// opacity counts: AppKit tints it to suit the menu, the appearance and the
/// highlighted item.
struct DiagramCanvas {
    /// The bitmap's context, in pixels, already flipped so that y grows downward.
    let context: CGContext
    /// Device pixels per point: 1 or 2.
    let scale: CGFloat

    // MARK: Shapes

    /// Fills `rect` with rounded corners.
    func fill(_ rect: CGRect, cornerRadius: CGFloat = DiagramMetrics.windowCornerRadius) {
        let pixels = pixelRect(rect)
        context.addPath(Self.roundedRect(pixels, radius: cornerRadius * scale))
        fillPath()
    }

    /// Draws a line of ``DiagramMetrics/lineWidth`` just inside the edge of `rect`.
    ///
    /// Drawn as the ring between two rounded rectangles, both on whole
    /// pixels, rather than by stroking a path: a stroke straddles its path,
    /// so a 1-pixel line on a whole-pixel edge would cover two half pixels.
    func outline(_ rect: CGRect, cornerRadius: CGFloat = DiagramMetrics.windowCornerRadius) {
        let outer = pixelRect(rect)
        let width = max(1, (DiagramMetrics.lineWidth * scale).rounded())
        let inner = outer.insetBy(dx: width, dy: width)
        context.addPath(Self.roundedRect(outer, radius: cornerRadius * scale))
        if !inner.isEmpty {
            let innerRadius = max(0, cornerRadius * scale - width)
            context.addPath(Self.roundedRect(inner, radius: innerRadius))
        }
        fillPath(rule: .evenOdd)
    }

    /// Fills the polygon through `points`, each moved to the nearest half pixel.
    ///
    /// Half pixels, not whole ones, so an arrowhead's tip can sit on the
    /// middle of a pixel row, level with a 1-pixel shaft.
    func fill(polygon points: [CGPoint]) {
        guard let first = points.first else { return }
        context.move(to: pixelPoint(first))
        for point in points.dropFirst() {
            context.addLine(to: pixelPoint(point))
        }
        context.closePath()
        fillPath()
    }

    /// Clears everything already drawn in `rect`, cutting its shape out of
    /// what's there, such as the + in a window.
    func clear(_ rect: CGRect, cornerRadius: CGFloat = 0) {
        let pixels = pixelRect(rect)
        context.saveGState()
        context.setBlendMode(.clear)
        context.addPath(Self.roundedRect(pixels, radius: cornerRadius * scale))
        context.fillPath()
        context.restoreGState()
    }

    /// Draws the SF Symbol `name` at `pointSize`, centered in `rect`.
    func symbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight, centeredIn rect: CGRect) {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize * scale, weight: weight)
        guard
            let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else { return }
        let area = pixelRect(rect)
        // On a whole pixel, which the symbol's own outlines are drawn for.
        let origin = CGPoint(
            x: (area.midX - image.size.width / 2).rounded(), y: (area.midY - image.size.height / 2).rounded())
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        image.draw(
            in: CGRect(origin: origin, size: image.size), from: .zero, operation: .sourceOver, fraction: 1,
            respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: Pixel grid

    /// `rect`, in pixels, with each edge on the nearest whole pixel and at
    /// least one pixel across.
    ///
    /// Each edge is rounded on its own, not the origin and the size, so two
    /// shapes that share an edge in points still share it in pixels.
    private func pixelRect(_ rect: CGRect) -> CGRect {
        let minX = (rect.minX * scale).rounded()
        let minY = (rect.minY * scale).rounded()
        let maxX = max(minX + 1, (rect.maxX * scale).rounded())
        let maxY = max(minY + 1, (rect.maxY * scale).rounded())
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// `point`, in pixels, on the nearest half pixel.
    private func pixelPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x * scale * 2).rounded() / 2, y: (point.y * scale * 2).rounded() / 2)
    }

    /// A rounded rectangle, its radius limited to half the shorter side, the
    /// most Core Graphics accepts.
    private static func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let radius = min(radius, rect.width / 2, rect.height / 2)
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// Fills the current path in black.
    private func fillPath(rule: CGPathFillRule = .winding) {
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath(using: rule)
    }
}
