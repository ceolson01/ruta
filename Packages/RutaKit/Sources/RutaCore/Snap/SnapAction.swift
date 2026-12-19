/// A way to place a single window on its display.
///
/// The raw values are stable identifiers, used in `ruta://` URLs and as
/// hotkey names. Don't change them once they ship.
public enum SnapAction: String, Hashable, Sendable, Codable, CaseIterable {
    case leftHalf = "left-half"
    case rightHalf = "right-half"
    case topHalf = "top-half"
    case bottomHalf = "bottom-half"

    case topLeft = "top-left"
    case topRight = "top-right"
    case bottomLeft = "bottom-left"
    case bottomRight = "bottom-right"

    case firstThird = "first-third"
    case centerThird = "center-third"
    case lastThird = "last-third"
    case firstTwoThirds = "first-two-thirds"
    case lastTwoThirds = "last-two-thirds"

    case maximize
    case center

    case larger
    case smaller

    case nextDisplay = "next-display"
    case previousDisplay = "previous-display"
}
