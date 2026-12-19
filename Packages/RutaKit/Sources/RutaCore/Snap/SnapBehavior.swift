/// What a ``SnapAction`` does, described in terms the planner knows how to compute.
///
/// ``SnapAction/behavior`` is the one table that says what each action means.
/// ``SnapPlanner`` only handles these four kinds of behavior and never looks
/// at individual actions, so adding an action such as "top two-thirds" is one
/// new line in the table rather than new planning code.
enum SnapBehavior: Hashable, Sendable {
    /// Fill the part of the usable area that the rule describes.
    case tile(TileRule)
    /// Keep the window's size and center it in the usable area.
    case center
    /// Grow or shrink the window by one step.
    case resize(ResizeDirection)
    /// Carry the window to a neighboring display.
    case moveToDisplay(DisplayDirection)
}

/// Which neighbor "next display" and "previous display" move a window to.
enum DisplayDirection: Hashable, Sendable {
    case next
    case previous

    /// The display after or before `display` in `layout`'s spatial order
    /// (left to right), wrapping around. Nil when there is only one display.
    func neighbor(of display: Display, in layout: ScreenLayout) -> Display? {
        switch self {
        case .next: layout.display(after: display)
        case .previous: layout.display(before: display)
        }
    }
}

extension SnapAction {
    /// What this action does.
    var behavior: SnapBehavior {
        switch self {
        case .leftHalf: .tile(.half(along: .horizontal, at: .leading))
        case .rightHalf: .tile(.half(along: .horizontal, at: .trailing))
        case .topHalf: .tile(.half(along: .vertical, at: .leading))
        case .bottomHalf: .tile(.half(along: .vertical, at: .trailing))

        case .topLeft: .tile(.quarter(horizontal: .leading, vertical: .leading))
        case .topRight: .tile(.quarter(horizontal: .trailing, vertical: .leading))
        case .bottomLeft: .tile(.quarter(horizontal: .leading, vertical: .trailing))
        case .bottomRight: .tile(.quarter(horizontal: .trailing, vertical: .trailing))

        case .firstThird: .tile(.alongLongAxis(.third, at: .leading))
        case .centerThird: .tile(.alongLongAxis(.third, at: .center))
        case .lastThird: .tile(.alongLongAxis(.third, at: .trailing))
        case .firstTwoThirds: .tile(.alongLongAxis(.twoThirds, at: .leading))
        case .lastTwoThirds: .tile(.alongLongAxis(.twoThirds, at: .trailing))

        case .maximize: .tile(.maximize)
        case .center: .center

        case .larger: .resize(.larger)
        case .smaller: .resize(.smaller)

        case .nextDisplay: .moveToDisplay(.next)
        case .previousDisplay: .moveToDisplay(.previous)
        }
    }
}
