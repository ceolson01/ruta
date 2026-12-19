import CoreGraphics

/// One connected display, with frames in global display coordinates.
public struct Display: Hashable, Sendable, Identifiable {
    public let id: DisplayID
    public let name: String
    /// The whole display.
    public let frame: CGRect
    /// The display minus the menu bar and the Dock. Layouts are placed inside this.
    public let visibleFrame: CGRect
    /// The display that holds the menu bar and defines the coordinate origin.
    public let isPrimary: Bool

    public init(id: DisplayID, name: String, frame: CGRect, visibleFrame: CGRect, isPrimary: Bool) {
        self.id = id
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.isPrimary = isPrimary
    }
}

/// A snapshot of every connected display.
public struct ScreenLayout: Hashable, Sendable {
    /// Displays in spatial order: left to right, ties broken top to bottom.
    /// "Next display" and "previous display" follow this order.
    public let displays: [Display]

    public init(displays: [Display]) {
        self.displays = displays.sorted { lhs, rhs in
            if lhs.frame.minX != rhs.frame.minX { return lhs.frame.minX < rhs.frame.minX }
            return lhs.frame.minY < rhs.frame.minY
        }
    }

    public var primary: Display? { displays.first(where: \.isPrimary) }
}
