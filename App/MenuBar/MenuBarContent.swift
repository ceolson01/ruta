import AppKit
import RutaCore
import RutaFeatures
import SwiftUI

/// The menu shown when the menu bar icon is clicked.
///
/// The access warning when there is one, then Ruta's actions in their
/// sections (``ActionSection``), each item with a diagram of what it does,
/// then the app's own items. Each part reads what it needs from the
/// environment. The menu knows nothing about use cases: items perform
/// commands through `performCommand`, and read live state (access, marks,
/// groups, hotkeys) that is observable, so the menu is always current.
///
/// Sections, not dividers, separate the parts: SwiftUI puts a separator
/// between neighbouring sections, and macOS hides any that would end up
/// doubled or at the top.
struct MenuBarContent: View {
    @Environment(\.openSettings) private var openSettings
    @Environment(SoftwareUpdate.self) private var softwareUpdate

    var body: some View {
        // Shows its own trailing divider, only when access is missing.
        AccessMenuSection()

        ForEach(ActionSection.allCases) { section in
            ActionMenuSection(section: section)
        }

        Section {
            Button("Settings…") { SettingsOpener(openSettings)() }
                .keyboardShortcut(",")
            Button("About Ruta") { SettingsOpener(openSettings)(tab: .about) }
            // The About tab shows how the check goes.
            Button("Check for Updates…") {
                SettingsOpener(openSettings)(tab: .about)
                softwareUpdate.check()
            }
            #if DEBUG
                DebugMenu()
            #endif
            Button("Quit Ruta") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

#Preview("Menu bar menu") {
    MenuBarContent()
        .previewEnvironment(marked: [WindowID(rawValue: (1)), WindowID(rawValue: (2))])
}

#Preview("No access") {
    MenuBarContent().previewEnvironment(access: .none)
}

#Preview("Some apps") {
    MenuBarContent().previewEnvironment(access: .someApps)
}
