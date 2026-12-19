import CoreGraphics
import RutaCore

/// The layouts Ruta applied, newest last, so "Undo Last Layout" can put
/// windows back where they were.
///
/// Each entry holds every window one command moved, with its frame before and
/// after. Undoing re-applies the "before" frames and removes the entry;
/// pressing undo again steps further back. Undoing isn't itself recorded, so
/// repeated presses walk back through history rather than bouncing between
/// two layouts.
///
/// ## Checked against fresh frames
/// Windows move all the time, so an entry is only trusted for the windows
/// that are still exactly where it left them (within
/// ``FrameMatch/tolerance``), as ``readiness(of:given:)`` decides when undo
/// is pressed. A window dragged by hand since, or moved by macOS when a
/// display went away, stays where it is now: putting it back would undo
/// something Ruta didn't do, or send it off-screen.
///
/// A plain value: ``CommandDispatcher`` owns one and is its only user.
struct UndoHistory {
    /// How many layouts are kept. Older ones are forgotten: by then the
    /// windows have usually moved on, and stepping back twenty layouts is
    /// already more than anyone does on purpose.
    static let capacity = 20

    /// The remembered layouts, oldest first. Every entry moved at least one
    /// window.
    private(set) var layouts: [[WindowMove]] = []

    /// Remembers a layout, forgetting the oldest beyond ``capacity``.
    ///
    /// Moves that left their window in place are dropped first, and a layout
    /// with nothing left isn't remembered: undoing it would change nothing,
    /// so the press would seem to do nothing while still costing the user a
    /// step back.
    mutating func record(_ moves: [WindowMove]) {
        let moved = moves.filter { !$0.leftWindowInPlace }
        guard !moved.isEmpty else { return }
        layouts.append(moved)
        if layouts.count > Self.capacity {
            layouts.removeFirst(layouts.count - Self.capacity)
        }
    }

    /// Forgets the layout at `index` in ``layouts``: once it has been undone,
    /// or when it can never be.
    mutating func remove(at index: Int) {
        layouts.remove(at: index)
    }

    /// What undoing a remembered layout can do right now.
    enum Readiness: Hashable {
        /// These windows are still where the layout left them: put them back.
        case ready([WindowMove])
        /// No window is where the layout left it, and some couldn't be read
        /// at all: they may be minimized, on another Space, in an app that
        /// isn't responding, or closed. Holds those windows' apps, so the
        /// caller can tell whether the windows may come back.
        case unreadable(owners: Set<ProcessID>)
        /// Every window has been moved since: nothing can be put back.
        case outdated
    }

    /// How `layout` stands against `frames`, each window's frame read fresh
    /// from Accessibility (windows that couldn't be read are missing).
    static func readiness(of layout: [WindowMove], given frames: [WindowID: CGRect]) -> Readiness {
        let ready = layout.filter { move in
            frames[move.window].map { FrameMatch.matches($0, move.after) } ?? false
        }
        guard ready.isEmpty else { return .ready(ready) }
        let unreadable = layout.filter { frames[$0.window] == nil }
        guard unreadable.isEmpty else { return .unreadable(owners: Set(unreadable.map(\.owner))) }
        return .outdated
    }
}
