#if DEBUG
    import AppKit
    import SwiftUI

    /// The Debug submenu, present only in Debug builds: writes the window dump
    /// and shows the file in Finder.
    ///
    /// The dump contains window titles, which is why it never ships.
    struct DebugMenu: View {
        @Environment(\.dumpWindows) private var dumpWindows

        var body: some View {
            Menu("Debug", systemImage: "ladybug") {
                // A direct call, not Ruta's own `debug/dump` URL: opening the
                // URL would bring Ruta to the front, and the dump would lose
                // the frontmost app and its focused window (see
                // `DumpWindowsAction`).
                Button("Dump Windows") {
                    dumpWindows()
                }
                Button("Reveal Dump in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([DebugDumpWriter.fileURL])
                }
            }
        }
    }

    #Preview("Debug") {
        DebugMenu().padding()
    }
#endif
