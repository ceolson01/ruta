import AppKit
import SwiftUI

/// Opens the Settings window on a chosen tab and brings it to the front.
///
/// Ruta is an `LSUIElement` app, so it is never active by default and its
/// Settings window would open behind other apps without `activate`.
struct SettingsOpener {
    private let openSettings: OpenSettingsAction

    /// An opener that uses SwiftUI's `openSettings` action from the environment.
    init(_ openSettings: OpenSettingsAction) {
        self.openSettings = openSettings
    }

    /// Opens Settings on `tab`, or on the tab used last when `tab` is nil.
    ///
    /// The Settings view restores its selection from `SettingsTab.storageKey`,
    /// so choosing a tab means storing it before the window opens.
    func callAsFunction(tab: SettingsTab? = nil) {
        if let tab {
            UserDefaults.standard.set(tab.rawValue, forKey: SettingsTab.storageKey)
        }
        openSettings()
        NSApp.activate()
    }
}
