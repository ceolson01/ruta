import CoreGraphics

/// Options for snapping a single window.
public struct SnapOptions: Hashable, Sendable, Codable {
    /// Pressing a snap hotkey again cycles sizes, for example ½ → ⅔ → ⅓.
    public var cycleOnRepeat: Bool
    /// How many points "larger" and "smaller" move each edge of a window per
    /// press. An edge that isn't pinned to the usable area's edge moves this
    /// far, so a free-floating window grows or shrinks by twice the step in
    /// each dimension, while a window snapped to the left half grows by one
    /// step, to the right.
    public var resizeStep: CGFloat
    /// Drag-to-snap: dropping a window on a screen edge or corner.
    public var snapAreas: SnapAreaOptions

    /// Options with Ruta's defaults for anything not given. Any values are
    /// accepted here; ``validated()`` forces them into range.
    public init(cycleOnRepeat: Bool = true, resizeStep: CGFloat = 30, snapAreas: SnapAreaOptions = SnapAreaOptions()) {
        self.cycleOnRepeat = cycleOnRepeat
        self.resizeStep = resizeStep
        self.snapAreas = snapAreas
    }
}

/// Options for drag-to-snap: dragging a window to a screen edge or corner.
public struct SnapAreaOptions: Hashable, Sendable, Codable {
    /// Whether dragging a window to a zone snaps it at all.
    public var isEnabled: Bool
    /// The zones that snap a window dropped in them. The others behave like
    /// any other part of the screen.
    public var enabledZones: Set<SnapZone>
    /// Whether a window Ruta snapped or tiled gets its own size back as soon
    /// as the user drags it away, as with macOS's own tiling.
    ///
    /// "Its own size" is the size it had before Ruta's latest streak of
    /// moves, the one Restore would give it. Only a window still at a size
    /// Ruta chose gets it back: one the user has made larger or smaller
    /// since keeps the size they gave it. It only applies while Snap Areas
    /// is on, because that's the only time Ruta watches the mouse and can
    /// see a window being dragged.
    public var restoresSizeWhenDraggedAway: Bool

    /// Drag-to-snap options; by default it's on, in every zone, and a
    /// window dragged away gets its own size back.
    public init(
        isEnabled: Bool = true, enabledZones: Set<SnapZone> = Set(SnapZone.allCases),
        restoresSizeWhenDraggedAway: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.enabledZones = enabledZones
        self.restoresSizeWhenDraggedAway = restoresSizeWhenDraggedAway
    }
}

/// A place on the screen edge that snaps a dragged window when released there.
///
/// The raw values are what the config file stores. Don't change them once
/// they ship.
public enum SnapZone: String, Hashable, Sendable, Codable, CaseIterable {
    /// The left edge, below the top corner: snaps to the left half.
    case leftEdge = "left-edge"
    /// The right edge, below the top corner: snaps to the right half.
    case rightEdge = "right-edge"
    /// The top edge, between the corners: maximizes.
    case topEdge = "top-edge"
    /// The top-left corner: snaps to the top-left quarter.
    case topLeftCorner = "top-left-corner"
    /// The top-right corner: snaps to the top-right quarter.
    case topRightCorner = "top-right-corner"
    /// The bottom-left corner: snaps to the bottom-left quarter.
    case bottomLeftCorner = "bottom-left-corner"
    /// The bottom-right corner: snaps to the bottom-right quarter.
    case bottomRightCorner = "bottom-right-corner"

    /// The snap action a release in this zone performs.
    public var action: SnapAction {
        switch self {
        case .leftEdge: .leftHalf
        case .rightEdge: .rightHalf
        case .topEdge: .maximize
        case .topLeftCorner: .topLeft
        case .topRightCorner: .topRight
        case .bottomLeftCorner: .bottomLeft
        case .bottomRightCorner: .bottomRight
        }
    }
}
