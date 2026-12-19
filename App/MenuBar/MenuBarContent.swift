import AppKit
import RutaCore
import SwiftUI

/// The menu shown when the menu bar icon is clicked.
///
/// Items call `performCommand` or `showAppPicker` from the environment, so
/// the menu knows nothing about use cases.
struct MenuBarContent: View {
    /// Carries out a command; wired by the composition root.
    @Environment(\.performCommand) private var performCommand
    /// Opens the app picker panel.
    @Environment(\.showAppPicker) private var showAppPicker
    /// SwiftUI's action that opens the Settings scene.
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu("Snap") {
            ForEach(SnapAction.allCases, id: \.self) { action in
                item(.snap(action))
            }
            Divider()
            item(.restore)
        }

        Divider()

        item(.tile(.frontmostApp))
        item(.tile(.allVisible))
        Button("Pick Apps to Tile…", systemImage: "checklist") { showAppPicker() }
        item(.tile(.marked))

        Divider()

        item(.toggleMark)
        item(.clearMarks)

        Menu("Groups", systemImage: "square.stack") {
            // Saved groups are listed here once the Groups tab can create them.
            Text("No groups yet")
        }

        Divider()

        item(.undoLayout)

        Divider()

        Button("Settings…") { show(nil) }
            .keyboardShortcut(",")
        Button("About Ruta") { show(.about) }
        Button("Quit Ruta") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// A menu item that performs `command`.
    private func item(_ command: RutaCommand) -> some View {
        Button(command.title, systemImage: command.symbolName) { performCommand(command) }
    }

    /// Opens Settings, on `tab` if given or else on the last tab used, and
    /// brings it to the front.
    ///
    /// Ruta is an `LSUIElement` app, so it is never active by default and its
    /// Settings window would open behind other apps without `activate`.
    private func show(_ tab: SettingsTab?) {
        if let tab {
            UserDefaults.standard.set(tab.rawValue, forKey: SettingsTab.storageKey)
        }
        openSettings()
        NSApp.activate()
    }
}

#Preview("Menu bar menu") {
    MenuBarContent()
}
