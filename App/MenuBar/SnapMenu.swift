import RutaCore
import SwiftUI

/// The Snap submenu: every snap action with its hotkey, then Restore.
struct SnapMenu: View {
    var body: some View {
        Menu("Snap", systemImage: "rectangle.lefthalf.filled") {
            ForEach(SnapAction.allCases, id: \.self) { action in
                CommandMenuItem(command: .snap(action))
            }
            Divider()
            CommandMenuItem(command: .restore)
        }
    }
}

#Preview("Snap") {
    SnapMenu().padding().previewEnvironment()
}
