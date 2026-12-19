import CoreGraphics

extension ScreenLayout {
    /// The display whose full frame contains `point`, if any.
    public func display(containing point: CGPoint) -> Display? {
        displays.first { $0.frame.contains(point) }
    }

    /// The display a window "belongs" to: the one its frame overlaps the most.
    ///
    /// A window entirely off-screen (it happens when displays are unplugged)
    /// belongs to the display whose center is nearest to the window's center.
    public func display(for rect: CGRect) -> Display? {
        let overlaps = displays.map { display in
            (display, display.frame.intersection(rect).area)
        }
        if let best = overlaps.max(by: { $0.1 < $1.1 }), best.1 > 0 {
            return best.0
        }
        return displays.min { lhs, rhs in
            lhs.frame.center.squaredDistance(to: rect.center) < rhs.frame.center.squaredDistance(to: rect.center)
        }
    }

    /// The display after `display` in spatial order, wrapping around.
    /// Returns nil when there is only one display.
    public func display(after display: Display) -> Display? {
        neighbor(of: display, offset: 1)
    }

    /// The display before `display` in spatial order, wrapping around.
    /// Returns nil when there is only one display.
    public func display(before display: Display) -> Display? {
        neighbor(of: display, offset: -1)
    }

    private func neighbor(of display: Display, offset: Int) -> Display? {
        guard displays.count > 1, let index = displays.firstIndex(where: { $0.id == display.id }) else {
            return nil
        }
        return displays[(index + offset).wrapped(into: displays.count)]
    }
}

extension Display {
    /// The area layouts may use: the visible frame minus the screen-edge gaps.
    public func usableFrame(gaps: GapOptions) -> CGRect {
        visibleFrame.inset(by: gaps.screenEdge)
    }
}

extension CGRect {
    /// Width × height, or 0 for a null rectangle.
    public var area: CGFloat {
        isNull ? 0 : width * height
    }

    /// The middle of the rectangle, used to find the nearest display.
    public var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}

extension CGPoint {
    /// The squared distance to `other`. Squared because callers only compare distances, so the root is wasted work.
    func squaredDistance(to other: CGPoint) -> CGFloat {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }
}
