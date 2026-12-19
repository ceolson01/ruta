import RutaCore
import SwiftUI
import os

/// A main-actor action that carries out a `RutaCommand`.
///
/// Views never talk to use cases directly. They call this wrapper, which the
/// composition root fills in. A named type (rather than a bare closure) gives
/// the environment key something clear to hold and a place for a doc comment.
struct PerformCommandAction {
    private let handler: @MainActor (RutaCommand) -> Void

    /// - Parameter handler: What to do with each command.
    init(_ handler: @escaping @MainActor (RutaCommand) -> Void) {
        self.handler = handler
    }

    /// Carries out `command`.
    func callAsFunction(_ command: RutaCommand) {
        handler(command)
    }
}

/// A main-actor action that opens the "pick apps to tile" panel.
///
/// Opening a panel is UI only, so it is not a `RutaCommand`.
struct ShowAppPickerAction {
    private let handler: @MainActor () -> Void

    /// - Parameter handler: What to do when the picker is requested.
    init(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    /// Opens the picker.
    func callAsFunction() {
        handler()
    }
}

extension EnvironmentValues {
    /// Carries out a `RutaCommand`. Injected at the root by the composition root.
    ///
    /// Until then the default logs instead of silently doing nothing, which
    /// makes missing wiring easy to spot.
    @Entry var performCommand = PerformCommandAction { command in
        Logger.ruta(.app).notice("performCommand not wired yet: \(String(describing: command))")
    }

    /// Opens the app picker. Injected at the root by the composition root.
    @Entry var showAppPicker = ShowAppPickerAction {
        Logger.ruta(.app).notice("showAppPicker not wired yet")
    }
}
