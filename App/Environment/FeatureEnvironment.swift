import RutaFeatures
import SwiftUI

/// The use cases and live state views read from the environment.
///
/// `View.rutaEnvironment(_:)` injects the real ones at the root of every
/// scene. The defaults here are placeholders with sample state, so previews
/// work without any setup; a preview that needs particular state injects its
/// own, such as `.environment(\.markedWindows, .preview([…]))`. Outside
/// previews, reading a default is a wiring bug, and ``EnvironmentPlaceholder``
/// logs it as a fault.
extension EnvironmentValues {
    /// The live config. Settings views read `config` and change it with
    /// `update(_:)`.
    @Entry var configController: ConfigController = .environmentDefault

    /// The marked windows, for the menu's "Marked (n)".
    @Entry var markedWindows: MarkedWindows = .environmentDefault

    /// How much Accessibility access Ruta has, kept current.
    @Entry var accessibilityStatus: AccessibilityStatus = .environmentDefault

    /// Every hotkey: for the Shortcuts tab's recorders and the menu's
    /// shortcut hints.
    @Entry var hotkeyCatalog: HotkeyCatalog = .environmentDefault
}

// The defaults above, each the one shared placeholder, reported through
// `EnvironmentPlaceholder` whenever it's read. Computed properties rather
// than calls in the `@Entry` declarations: `@Entry` re-evaluates its default
// on every read, and only a plain property reference shows it (and the
// reader) that the same object comes back each time.

extension ConfigController {
    /// The environment's default: ``placeholder``, reported as missing.
    static var environmentDefault: ConfigController {
        EnvironmentPlaceholder.value(placeholder, for: "configController")
    }
}

extension MarkedWindows {
    /// The environment's default: ``placeholder``, reported as missing.
    static var environmentDefault: MarkedWindows {
        EnvironmentPlaceholder.value(placeholder, for: "markedWindows")
    }
}

extension AccessibilityStatus {
    /// The environment's default: ``placeholder``, reported as missing.
    static var environmentDefault: AccessibilityStatus {
        EnvironmentPlaceholder.value(placeholder, for: "accessibilityStatus")
    }
}

extension HotkeyCatalog {
    /// The environment's default: ``placeholder``, reported as missing.
    static var environmentDefault: HotkeyCatalog {
        EnvironmentPlaceholder.value(placeholder, for: "hotkeyCatalog")
    }
}

extension View {
    /// Injects everything from `environment` that views use: the actions
    /// (`performCommand`, `showAppPicker`, and `dumpWindows` in Debug builds)
    /// and the live state.
    func rutaEnvironment(_ environment: AppEnvironment) -> some View {
        self
            .environment(\.performCommand, PerformCommandAction(environment.perform))
            .environment(\.showAppPicker, ShowAppPickerAction(environment.appPicker.show))
            .environment(\.configController, environment.configuration)
            .environment(\.markedWindows, environment.marks)
            .environment(\.accessibilityStatus, environment.accessibility)
            .environment(\.hotkeyCatalog, environment.hotkeys)
            #if DEBUG
                .environment(\.dumpWindows, DumpWindowsAction(environment.debugDump.requestDump))
            #endif
    }
}
