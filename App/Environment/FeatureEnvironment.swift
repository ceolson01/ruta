import RutaCore
import RutaFeatures
import SwiftUI

// How views reach Ruta's live state.
//
// The models views observe (`ConfigController`, `MarkedWindows`,
// `AccessibilityStatus`, `HotkeyCatalog`, `LaunchAtLogin` and
// `SoftwareUpdate`) are `@Observable` classes, so they travel through SwiftUI's type-keyed
// environment: `.environment(model)` puts one in,
// `@Environment(ConfigController.self)` reads it. There is no
// default value. A view that reads a model nobody injected stops with
// SwiftUI's "No Observable object of type ... found" error the first time it
// appears, rather than quietly showing sample state whose changes go
// nowhere. Previews inject preview instances with `previewEnvironment(...)`.
//
// The actions (`performCommand`, `showAppPicker`, `dumpWindows`) are plain
// values, so they use `@Entry` keys whose defaults report the missing wiring
// only when called (see `MissingEnvironmentAction`).

extension EnvironmentValues {
    /// The app's name as Finder and System Settings show it, for copy that
    /// tells the user what to look for there. The default is the release
    /// build's name; ``View/rutaEnvironment(_:)`` sets the running build's.
    @Entry var appName = "Ruta"
}

extension View {
    /// Injects everything from `environment` that views use: the app's name,
    /// the live state models and the actions (`performCommand`, `showAppPicker`,
    /// `openAccessibilitySettings`, `moveBesideSystemSettings`, and
    /// `dumpWindows` in Debug builds).
    /// Applied at the root of every scene.
    func rutaEnvironment(_ environment: AppEnvironment) -> some View {
        self
            .environment(\.appName, environment.appName)
            .environment(\.performCommand, PerformCommandAction(environment.perform))
            .environment(\.showAppPicker, ShowAppPickerAction(environment.appPicker.show))
            .environment(
                \.openAccessibilitySettings,
                OpenAccessibilitySettingsAction(environment.settingsCompanion.openSettings(movingBeside:))
            )
            .environment(
                \.moveBesideSystemSettings,
                MoveBesideSystemSettingsAction(environment.settingsCompanion.moveBesideSystemSettings)
            )
            .environment(environment.configuration)
            .environment(environment.marks)
            .environment(environment.accessibility)
            .environment(environment.hotkeys)
            .environment(environment.launchAtLogin)
            .environment(environment.softwareUpdate)
            #if DEBUG
                .environment(\.dumpWindows, DumpWindowsAction(environment.debugDump.requestDump))
            #endif
    }
}
