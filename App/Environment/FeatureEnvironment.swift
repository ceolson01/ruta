import RutaFeatures
import SwiftUI

/// The use cases and live state views read from the environment.
///
/// `View.rutaEnvironment(_:)` injects the real ones at the root of every
/// scene. The defaults here are placeholders with sample state, so previews
/// work without any setup; a preview that needs particular state injects its
/// own, such as `.environment(\.markedWindows, .preview([…]))`.
extension EnvironmentValues {
    /// The live config. Settings views read `config` and change it with
    /// `update(_:)`.
    @Entry var configController: ConfigController = .placeholder

    /// The marked windows, for the menu's "Marked (n)".
    @Entry var markedWindows: MarkedWindows = .placeholder

    /// How much Accessibility access Ruta has, kept current.
    @Entry var accessibilityStatus: AccessibilityStatus = .placeholder

    /// Every hotkey: for the Shortcuts tab's recorders and the menu's
    /// shortcut hints.
    @Entry var hotkeyCatalog: HotkeyCatalog = .placeholder
}

extension View {
    /// Injects everything from `environment` that views use: the actions
    /// (`performCommand`, `showAppPicker`) and the live state.
    func rutaEnvironment(_ environment: AppEnvironment) -> some View {
        self
            .environment(\.performCommand, PerformCommandAction(environment.perform))
            .environment(\.showAppPicker, ShowAppPickerAction(environment.appPicker.show))
            .environment(\.configController, environment.configuration)
            .environment(\.markedWindows, environment.marks)
            .environment(\.accessibilityStatus, environment.accessibility)
            .environment(\.hotkeyCatalog, environment.hotkeys)
    }
}
