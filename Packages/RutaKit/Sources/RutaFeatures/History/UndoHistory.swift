/// The layouts Ruta applied, newest last, so "Undo Layout" can put windows
/// back where they were.
///
/// Each entry holds every window one command moved, with its frame before and
/// after. Undoing re-applies the "before" frames of the newest entry and
/// removes it; pressing undo again steps further back. Undoing isn't itself
/// recorded, so repeated presses walk back through history rather than
/// bouncing between two layouts.
///
/// A plain value: ``CommandDispatcher`` owns one and is its only user.
struct UndoHistory {
    /// How many layouts are kept. Older ones are forgotten: by then the
    /// windows have usually moved on, and stepping back twenty layouts is
    /// already more than anyone does on purpose.
    static let capacity = 20

    /// The remembered layouts, oldest first. Never empty entries.
    private(set) var layouts: [[WindowMove]] = []

    /// The newest layout, the one undo puts back.
    var last: [WindowMove]? { layouts.last }

    /// Remembers a layout, forgetting the oldest beyond ``capacity``. A layout
    /// that moved nothing isn't remembered: there would be nothing to undo.
    mutating func record(_ moves: [WindowMove]) {
        guard !moves.isEmpty else { return }
        layouts.append(moves)
        if layouts.count > Self.capacity {
            layouts.removeFirst(layouts.count - Self.capacity)
        }
    }

    /// Forgets the newest layout, once it has been undone.
    mutating func removeLast() {
        _ = layouts.popLast()
    }
}
