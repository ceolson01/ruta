import RutaCore
import SwiftUI

/// One section of the menu: a heading and an item per action in the
/// section (see ``ActionSection``).
///
/// The tiling section also holds the Groups submenu, since tiling a saved
/// group is tiling too.
struct ActionMenuSection: View {
    /// The section shown.
    let section: ActionSection

    var body: some View {
        ActionSectionView(section: section) {
            ForEach(section.actions, id: \.self) { action in
                ActionMenuItem(action: action)
            }
            if section == .tiling {
                GroupsMenu()
            }
        }
    }
}

#Preview("Tiling") {
    ActionMenuSection(section: .tiling).padding().previewEnvironment()
}

#Preview("Marked windows, two marked") {
    ActionMenuSection(section: .markedWindows)
        .padding()
        .previewEnvironment(marked: [WindowID(rawValue: 1), WindowID(rawValue: 2)])
}

#Preview("Thirds") {
    ActionMenuSection(section: .thirds).padding().previewEnvironment()
}
