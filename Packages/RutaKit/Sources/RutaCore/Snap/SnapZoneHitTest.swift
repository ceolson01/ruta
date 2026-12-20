import CoreGraphics

/// A snap zone under the pointer, and the display it's on.
public struct SnapZoneHit: Hashable, Sendable {
    /// The zone the pointer is in.
    public let zone: SnapZone
    /// The display whose edge the zone lies on: the one the window snaps on.
    public let display: Display

    /// The pointer is in `zone` on `display`.
    public init(zone: SnapZone, display: Display) {
        self.zone = zone
        self.display = display
    }
}

/// Finds the snap zone under the pointer while a window is being dragged.
/// Pure geometry: no side effects, no system calls.
///
/// ## Bands
/// Each screen edge has a thin *band* along it, ``edgeDepth`` points deep.
/// The pointer can't move past a screen edge, so a pointer pushed against
/// one always sits inside its band, however fast it got there. The band is
/// thin so a window dragged close to an edge, but not pushed against it,
/// doesn't snap.
///
/// The top band is at least as deep as the menu bar. A dragged window stops
/// below the menu bar while the pointer carries on into it, so anywhere in
/// the menu bar counts as the top edge. A display without a menu bar (one
/// with it hidden, or a second display when only the main one has it) has a
/// top band as deep as the others.
///
/// ## Zones
/// - The left, right and top edges are each their band.
/// - A corner is where two bands meet, reaching ``cornerLength`` points
///   further along each band, so it's easy to hit without aiming for the
///   very last pixel.
/// - The bottom edge has no zone of its own; its band only serves the two
///   bottom corners.
///
/// Corners take precedence over edges, and the top edge over the side edges
/// (only where a corner is turned off do the top and side bands both claim
/// a point).
///
/// ## Edges shared with another display
/// Where another display adjoins an edge, the pointer doesn't stop: it
/// crosses into the neighbor. So that stretch of the edge has no band. The
/// pointer can't be pushed against it, so a band there would only flash a
/// preview whenever a window is dragged from one display to the other, and
/// snap a window dropped near the border by accident. Only the stretch the
/// neighbor covers loses its band: beside a shorter neighbor, the rest of
/// the edge still stops the pointer and still snaps. A corner next to a
/// shared edge is still reachable from the band that remains, such as the
/// top band at the top-right corner of the left one of two displays.
///
/// ## Zones turned off
/// A zone that's turned off gives its place to the next zone in line that
/// covers the point. With the corners off, the top and side edges reach all
/// the way into the corners, so that part of each edge snaps like the rest
/// of it rather than doing nothing.
public struct SnapZoneHitTest: Hashable, Sendable {
    /// How deep the band along each screen edge is, in points. The top band
    /// is at least as deep as the menu bar.
    public let edgeDepth: CGFloat
    /// How far a corner reaches along a band, in points, past the band it
    /// meets.
    public let cornerLength: CGFloat

    /// The sizes in use: 5-point bands, and corners that reach 25 points
    /// from each screen edge (more below the menu bar). Five points is enough
    /// for a pointer pushed against an edge, on any display, and too thin to
    /// catch a window merely dragged near one.
    public static let standard = SnapZoneHitTest(edgeDepth: 5, cornerLength: 20)

    /// The order zones claim a point that several of them cover.
    static let precedence: [SnapZone] = [
        .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner, .topEdge, .leftEdge, .rightEdge,
    ]

    /// A hit test with bands `edgeDepth` deep and corners reaching
    /// `cornerLength` along them.
    public init(edgeDepth: CGFloat, cornerLength: CGFloat) {
        self.edgeDepth = edgeDepth
        self.cornerLength = cornerLength
    }

    /// The zone the pointer is in, or nil when it's in none of `zones`.
    ///
    /// - Parameters:
    ///   - point: The pointer, in global display coordinates.
    ///   - layout: Every connected display, to find the one under the
    ///     pointer and the edges it shares with others.
    ///   - zones: The zones that are turned on.
    public func hit(at point: CGPoint, in layout: ScreenLayout, zones: Set<SnapZone>) -> SnapZoneHit? {
        guard !zones.isEmpty, let display = layout.display(containing: point) else { return nil }
        let region = PointerRegion(point: point, display: display, layout: layout, test: self)
        guard let zone = Self.precedence.first(where: { zones.contains($0) && region.isIn($0) }) else { return nil }
        return SnapZoneHit(zone: zone, display: display)
    }
}

/// Which bands, and which corners' reach, one pointer position is in on
/// one display.
private struct PointerRegion {
    let inLeftBand: Bool
    let inRightBand: Bool
    let inTopBand: Bool
    let inBottomBand: Bool
    let nearLeft: Bool
    let nearRight: Bool
    let nearTop: Bool
    let nearBottom: Bool

    init(point: CGPoint, display: Display, layout: ScreenLayout, test: SnapZoneHitTest) {
        let frame = display.frame
        let depth = test.edgeDepth
        // The menu bar is the strip between the top of the display and the
        // top of its visible frame (which leaves the Dock out of the sides
        // and bottom, never the top).
        let topDepth = max(depth, display.visibleFrame.minY - frame.minY)

        /// Whether the pointer stops at the edge where `across` lies just
        /// beyond it, or crosses into another display there.
        func stopsPointer(across: CGPoint) -> Bool {
            layout.display(containing: across) == nil
        }

        inLeftBand = point.x < frame.minX + depth && stopsPointer(across: CGPoint(x: frame.minX - 1, y: point.y))
        inRightBand = point.x >= frame.maxX - depth && stopsPointer(across: CGPoint(x: frame.maxX, y: point.y))
        inTopBand = point.y < frame.minY + topDepth && stopsPointer(across: CGPoint(x: point.x, y: frame.minY - 1))
        inBottomBand = point.y >= frame.maxY - depth && stopsPointer(across: CGPoint(x: point.x, y: frame.maxY))

        let reach = test.cornerLength
        nearLeft = point.x < frame.minX + depth + reach
        nearRight = point.x >= frame.maxX - depth - reach
        nearTop = point.y < frame.minY + topDepth + reach
        nearBottom = point.y >= frame.maxY - depth - reach
    }

    /// Whether the pointer is in `zone`'s area, whether or not it's on.
    func isIn(_ zone: SnapZone) -> Bool {
        switch zone {
        case .topLeftCorner: (inLeftBand || inTopBand) && nearLeft && nearTop
        case .topRightCorner: (inRightBand || inTopBand) && nearRight && nearTop
        case .bottomLeftCorner: (inLeftBand || inBottomBand) && nearLeft && nearBottom
        case .bottomRightCorner: (inRightBand || inBottomBand) && nearRight && nearBottom
        case .topEdge: inTopBand
        case .leftEdge: inLeftBand
        case .rightEdge: inRightBand
        }
    }
}
