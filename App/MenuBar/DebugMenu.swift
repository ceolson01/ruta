#if DEBUG
    import AppKit
    import RutaCore
    import SwiftUI
    import os

    /// The Debug submenu, present only in Debug builds: writes the window dump
    /// and shows the file in Finder.
    ///
    /// The dump contains window titles, which is why it never ships.
    struct DebugMenu: View {
        @Environment(\.openURL) private var openURL

        var body: some View {
            Menu("Debug", systemImage: "ladybug") {
                Button("Dump Windows", action: dumpWindows)
                Button("Reveal Dump in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([DebugDumpWriter.fileURL])
                }
            }
        }

        /// Asks for a dump the same way the end-to-end tests do: through the
        /// `<scheme>://debug/dump` URL. The menu has no direct handle on the
        /// dump writer (the environment doesn't expose it), and going through
        /// the URL runs the exact code path the tests exercise.
        private func dumpWindows() {
            guard let scheme = Bundle.main.object(forInfoDictionaryKey: "RutaURLScheme") as? String,
                let url = URL(string: "\(scheme)://debug/dump")
            else {
                Logger.ruta(.app).fault("Cannot dump windows: Info.plist has no valid RutaURLScheme")
                return
            }
            openURL(url)
        }
    }

    #Preview("Debug") {
        DebugMenu().padding()
    }
#endif
