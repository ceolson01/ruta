import RutaCore
import RutaFeatures
import SwiftUI

/// A menu item for one of Ruta's actions: its diagram, its title and its
/// hotkey, as the menu should show it right now.
///
/// Reads everything else from the environment, so a section only says which
/// action it wants. Choosing the item goes through the same environment
/// actions as everything else in the app: a command through
/// `performCommand`, the app picker through `showAppPicker`.
struct ActionMenuItem: View {
    @Environment(\.performCommand) private var performCommand
    @Environment(\.showAppPicker) private var showAppPicker
    @Environment(HotkeyCatalog.self) private var hotkeyCatalog
    @Environment(MarkedWindows.self) private var markedWindows

    /// The action to perform.
    let action: HotkeyAction
    /// Replaces the action's own title, for an item that names its subject,
    /// such as a saved group.
    var title: String?

    var body: some View {
        HotkeyHintButton(
            title: displayedTitle, icon: action.icon, hotkey: hotkeyCatalog.entry(for: action)?.name,
            action: perform
        )
        .disabled(!isAvailable)
    }

    /// The title, with the number of marked windows on the item that tiles them.
    ///
    /// Only that item reads the marks, so only it is redrawn when they change.
    private var displayedTitle: String {
        let title = title ?? action.title
        guard action == .command(.tile(.marked)) else { return title }
        return "\(title) (\(markedWindows.count))"
    }

    /// Whether choosing the item can do anything now: tiling or clearing the
    /// marked windows needs at least one.
    private var isAvailable: Bool {
        switch action {
        case .command(.tile(.marked)), .command(.clearMarks): markedWindows.count > 0
        default: true
        }
    }

    /// Carries out the action. From the menu, the app picker only opens:
    /// it can't already be open while the menu is.
    private func perform() {
        switch action {
        case .command(let command): performCommand(command)
        case .toggleAppPicker: showAppPicker()
        }
    }
}

#Preview("Items") {
    VStack(alignment: .leading) {
        ActionMenuItem(action: .command(.snap(.leftHalf)))
        ActionMenuItem(action: .command(.tile(.marked)))
        ActionMenuItem(action: .toggleAppPicker)
    }
    .padding()
    .previewEnvironment(marked: [WindowID(rawValue: 1), WindowID(rawValue: 2)])
}
