import RutaCore
import RutaFeatures
import os

/// Shows the "pick apps to tile" panel: a keyboard-driven checklist of
/// running apps that tiles the chosen ones together with
/// ``TileScope/apps(bundleIDs:)``.
///
/// - Important: This is a stub with the final interface. The panel itself
///   is built in a later step and will keep this initializer and ``show()``,
///   so the hotkey, the menu and `AppEnvironment` don't change. For now
///   ``show()`` only logs.
final class AppPickerController {
    /// Lists the running apps to pick from.
    private let windows: any WindowProviding
    /// Supplies the saved groups and ignored apps the picker will show.
    private let configuration: ConfigController
    /// Runs the tile command for the picked apps.
    private let perform: @MainActor (RutaCommand) -> Void

    /// - Parameters:
    ///   - windows: Lists the running apps.
    ///   - configuration: The live config.
    ///   - perform: Runs the command the picker produces.
    init(
        windows: any WindowProviding, configuration: ConfigController,
        perform: @escaping @MainActor (RutaCommand) -> Void
    ) {
        self.windows = windows
        self.configuration = configuration
        self.perform = perform
    }

    /// Shows the picker, or brings it to the front.
    func show() {
        Logger.ruta(.app).notice("The app picker isn't built yet")
    }
}
