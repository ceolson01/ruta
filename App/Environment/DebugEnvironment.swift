#if DEBUG
    import SwiftUI

    /// A main-actor action that writes the debug dump. Debug builds only,
    /// like the dump itself, because the dump contains window titles.
    ///
    /// The Debug menu calls this rather than opening Ruta's own `debug/dump`
    /// URL. Opening a URL brings the app that handles it to the front, here
    /// Ruta itself, and with Ruta in front the dump can no longer see which
    /// app the user was in or its focused window: the very state someone
    /// debugging a command wants to see. A menu bar menu doesn't activate
    /// Ruta, so a direct call leaves the user's app in front.
    struct DumpWindowsAction {
        private let handler: @MainActor () -> Void

        /// - Parameter handler: Queues a dump.
        init(_ handler: @escaping @MainActor () -> Void) {
            self.handler = handler
        }

        /// Queues a dump behind any command already waiting, as the URL does.
        func callAsFunction() {
            handler()
        }
    }

    extension EnvironmentValues {
        /// Writes the debug dump. Injected at the root of every scene by
        /// `rutaEnvironment(_:)`; the default only reports that it wasn't.
        @Entry var dumpWindows = DumpWindowsAction {
            MissingEnvironmentAction.reportMissing("dumpWindows")
        }
    }
#endif
