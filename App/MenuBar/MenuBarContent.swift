import AppKit
import RutaCore
import SwiftUI

/// The menu shown when the menu bar icon is clicked.
///
/// A list of small sections, each reading what it needs from the
/// environment. The menu knows nothing about use cases: items perform
/// commands through `performCommand`, and read live state (access, marks,
/// groups, hotkeys) that is observable, so the menu is always current.
struct MenuBarContent: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Shows its own trailing divider, only when access is missing.
        AccessMenuSection()

        SnapMenu()

        Divider()

        TilingMenuSection()

        Divider()

        GroupsMenu()

        Divider()

        CommandMenuItem(command: .undoLayout)

        Divider()

        Button("Settings…") { SettingsOpener(openSettings)() }
            .keyboardShortcut(",")
        Button("About Ruta") { SettingsOpener(openSettings)(tab: .about) }
        #if DEBUG
            DebugMenu()
        #endif
        Button("Quit Ruta") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

#Preview("Menu bar menu") {
    MenuBarContent()
        .environment(\.markedWindows, .preview([WindowID(rawValue: (1)), WindowID(rawValue: (2))]))
}

#Preview("No access") {
    MenuBarContent().environment(\.accessibilityStatus, .preview(.none))
}

#Preview("Some apps") {
    MenuBarContent().environment(\.accessibilityStatus, .preview(.someApps))
}
