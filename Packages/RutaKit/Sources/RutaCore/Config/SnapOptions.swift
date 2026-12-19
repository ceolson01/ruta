import CoreGraphics

/// Options for snapping a single window.
public struct SnapOptions: Hashable, Sendable, Codable {
    /// Pressing a snap hotkey again cycles sizes, for example ½ → ⅔ → ⅓.
    public var cycleOnRepeat: Bool
    /// How many points "larger" and "smaller" grow or shrink a window per press.
    public var resizeStep: CGFloat
    public var snapAreas: SnapAreaOptions

    public init(cycleOnRepeat: Bool = true, resizeStep: CGFloat = 30, snapAreas: SnapAreaOptions = SnapAreaOptions()) {
        self.cycleOnRepeat = cycleOnRepeat
        self.resizeStep = resizeStep
        self.snapAreas = snapAreas
    }
}

/// Options for drag-to-snap: dragging a window to a screen edge or corner.
public struct SnapAreaOptions: Hashable, Sendable, Codable {
    public var isEnabled: Bool
    public var enabledZones: Set<SnapZone>

    public init(isEnabled: Bool = true, enabledZones: Set<SnapZone> = Set(SnapZone.allCases)) {
        self.isEnabled = isEnabled
        self.enabledZones = enabledZones
    }
}

/// A place on the screen edge that snaps a dragged window when released there.
public enum SnapZone: String, Hashable, Sendable, Codable, CaseIterable {
    case leftEdge = "left-edge"
    case rightEdge = "right-edge"
    case topEdge = "top-edge"
    case topLeftCorner = "top-left-corner"
    case topRightCorner = "top-right-corner"
    case bottomLeftCorner = "bottom-left-corner"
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
