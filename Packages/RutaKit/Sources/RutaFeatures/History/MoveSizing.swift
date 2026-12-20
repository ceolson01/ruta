import RutaCore

/// Who chose the size one of Ruta's moves left a window at, as
/// ``RestoreFrames`` keeps track of it.
///
/// A window dragged away gets its own size back only when the size it has is
/// one Ruta chose by placing it: a snapped or tiled window, as the setting
/// promises. A size the user picked, a step at a time with Make Larger or
/// Make Smaller, is theirs. Giving it away would be worse than doing
/// nothing: that resize is part of the drag, not a command, so neither Undo
/// nor Restore could bring the size back.
enum MoveSizing: Hashable, Sendable {
    /// Ruta chose the size by placing the window in a set part of the
    /// screen, whatever size it had: a snap that fills one (halves,
    /// quarters, thirds, maximize), a window dropped on a snap zone, or a
    /// grid tile.
    case chosenByRuta
    /// The user chose the size: Make Larger and Make Smaller step it from
    /// the size the window had, at the user's say, and Restore puts back
    /// the user's own frame.
    case chosenByUser
    /// The move says nothing new about the size, so whoever chose it before
    /// still did: centering and moving to another display keep the size the
    /// window had, and undo puts back an earlier layout. (Undo could be
    /// putting back either kind of size; the streak keeps what it knew
    /// rather than guess.)
    case asBefore

    /// Who chose the size `action` leaves a window at.
    ///
    /// Read from ``SnapAction/effect``, RutaCore's public account of what
    /// each action does, taken from the same table the planner works from.
    /// The switch lists every effect, so a new kind of action can't be
    /// added without deciding here who chooses its size.
    init(_ action: SnapAction) {
        switch action.effect {
        case .fills: self = .chosenByRuta
        case .grows, .shrinks: self = .chosenByUser
        case .centers, .movesToNextDisplay, .movesToPreviousDisplay: self = .asBefore
        }
    }

    /// Whether the size a move of this kind leaves is one Ruta chose, given
    /// whether the size before the move was (`wasRutas`).
    func leavesRutasSize(after wasRutas: Bool) -> Bool {
        switch self {
        case .chosenByRuta: true
        case .chosenByUser: false
        case .asBefore: wasRutas
        }
    }
}
