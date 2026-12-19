/// A way to place a single window on its display.
///
/// The raw values are stable identifiers, used in `ruta://` URLs and as
/// hotkey names. Don't change them once they ship.
///
/// `behavior` says what each one does; ``SnapPlanner`` computes the frame.
public enum SnapAction: String, Hashable, Sendable, Codable, CaseIterable {
    /// The left half of the usable area. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case leftHalf = "left-half"
    /// The right half. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case rightHalf = "right-half"
    /// The top half. Repeat presses cycle ½ → ⅔ → ⅓ of the height.
    case topHalf = "top-half"
    /// The bottom half. Repeat presses cycle ½ → ⅔ → ⅓ of the height.
    case bottomHalf = "bottom-half"

    /// The top-left quarter. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case topLeft = "top-left"
    /// The top-right quarter. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case topRight = "top-right"
    /// The bottom-left quarter. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case bottomLeft = "bottom-left"
    /// The bottom-right quarter. Repeat presses cycle ½ → ⅔ → ⅓ of the width.
    case bottomRight = "bottom-right"

    /// The first third along the display's long axis: the left third on a
    /// landscape display, the top third on a portrait one.
    case firstThird = "first-third"
    /// The middle third along the display's long axis.
    case centerThird = "center-third"
    /// The last third along the display's long axis: right, or bottom.
    case lastThird = "last-third"
    /// The first two-thirds along the display's long axis.
    case firstTwoThirds = "first-two-thirds"
    /// The last two-thirds along the display's long axis.
    case lastTwoThirds = "last-two-thirds"

    /// The whole usable area.
    case maximize
    /// The window's current size, centered in the usable area.
    case center

    /// Grow by ``SnapOptions/resizeStep`` at each edge not pinned to the
    /// usable area's edge.
    case larger
    /// Shrink by ``SnapOptions/resizeStep`` at each edge not pinned to the
    /// usable area's edge, down to a minimum size.
    case smaller

    /// The same place on the next display, left to right, wrapping around.
    case nextDisplay = "next-display"
    /// The same place on the previous display, right to left, wrapping around.
    case previousDisplay = "previous-display"
}
