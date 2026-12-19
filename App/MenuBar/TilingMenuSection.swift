import RutaCore
import RutaFeatures
import SwiftUI

/// The tiling items: tile the frontmost app, everything visible, picked apps
/// or the marked windows, and the commands that manage marks.
struct TilingMenuSection: View {
    @Environment(\.markedWindows) private var markedWindows
    @Environment(\.hotkeyCatalog) private var hotkeyCatalog
    @Environment(\.showAppPicker) private var showAppPicker

    var body: some View {
        CommandMenuItem(command: .tile(.frontmostApp))
        CommandMenuItem(command: .tile(.allVisible))
        HotkeyHintButton(
            title: "Pick Apps…", symbolName: TileScope.apps(bundleIDs: []).symbolName,
            hotkey: hotkeyCatalog.entry(for: .showAppPicker)?.name
        ) {
            showAppPicker()
        }

        // Nothing to tile until a window is marked.
        CommandMenuItem(command: .tile(.marked), title: "\(TileScope.marked.title) (\(markedWindows.count))")
            .disabled(markedWindows.count == 0)

        Divider()

        CommandMenuItem(command: .toggleMark)
        CommandMenuItem(command: .clearMarks)
            .disabled(markedWindows.count == 0)
    }
}

#Preview("Nothing marked") {
    TilingMenuSection().padding()
}

#Preview("Three marked") {
    TilingMenuSection()
        .environment(
            \.markedWindows, .preview([WindowID(rawValue: (1)), WindowID(rawValue: (2)), WindowID(rawValue: (3))])
        )
        .padding()
}
