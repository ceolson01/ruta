import RutaCore
import SwiftUI

/// The sections the menu bar menu lists Ruta's actions in, in menu order.
///
/// The Shortcuts settings tab lists its hotkeys under the same sections in
/// the same order, so an action is in the same place in both, with the same
/// diagram. ``actions`` is the one list of what goes where: neither the menu
/// nor Settings lists actions of its own. That's why it lives here, beside
/// ``UserAction``, rather than with either of them.
///
/// Snapping is split the way the actions are alike, so a long list becomes
/// a few short ones to scan: the halves, the quarters, the thirds, the
/// actions that size or place a window without a fixed region, and the
/// display moves. Snapping comes first, so the everyday
/// actions are nearest the top; tiling and marked windows follow. Undo
/// comes last, on its own: it takes back a snap as well as a tiling.
///
/// The cases are declared in menu order: `allCases` is that order.
enum ActionSection: CaseIterable, Identifiable {
    case halves
    case quarters
    case thirds
    case sizeAndPosition
    case displays
    case tiling
    case markedWindows
    case undo

    /// `Identifiable` conformance: each case is its own identity.
    var id: Self { self }

    /// The section's heading, or nil when the section needs none.
    var title: String? {
        switch self {
        case .halves: "Halves"
        case .quarters: "Quarters"
        case .thirds: "Thirds"
        case .sizeAndPosition: "Size and Position"
        case .displays: "Displays"
        case .tiling: "Tiling"
        case .markedWindows: "Marked Windows"
        // "Undo Last Layout" says it all.
        case .undo: nil
        }
    }

    /// The actions in the section, in order.
    ///
    /// Saved groups aren't here: the menu lists them in a submenu of the
    /// tiling section, and Settings records their hotkeys in the Groups tab.
    var actions: [UserAction] {
        switch self {
        case .halves:
            Self.snaps(.leftHalf, .rightHalf, .topHalf, .bottomHalf)
        case .quarters:
            Self.snaps(.topLeft, .topRight, .bottomLeft, .bottomRight)
        case .thirds:
            Self.snaps(.firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds)
        case .sizeAndPosition:
            // Smaller before larger, like the − and = keys they default to.
            Self.snaps(.maximize, .center, .smaller, .larger) + [.command(.restore)]
        case .displays:
            // Previous before next, like the ← and → keys they default to.
            Self.snaps(.previousDisplay, .nextDisplay)
        case .tiling:
            [.command(.tile(.frontmostApp)), .command(.tile(.allVisible)), .toggleAppPicker]
        case .markedWindows:
            [.command(.toggleMark), .command(.tile(.marked)), .command(.clearMarks)]
        case .undo:
            [.command(.undoLayout)]
        }
    }

    /// An action that snaps for each of `snaps`, in order.
    private static func snaps(_ snaps: SnapAction...) -> [UserAction] {
        snaps.map { .command(.snap($0)) }
    }
}

/// A `Section` for an ``ActionSection``: headed by its title, or with no
/// heading when it has none.
///
/// In a menu, SwiftUI turns the heading into a real section header item
/// (`NSMenuItem.sectionHeader(title:)`) with a separator above it; in a
/// grouped form, into the section's header.
struct ActionSectionView<Content: View>: View {
    /// The section shown.
    let section: ActionSection
    /// The section's rows.
    @ViewBuilder let content: Content

    var body: some View {
        if let title = section.title {
            Section(title) { content }
        } else {
            Section { content }
        }
    }
}
