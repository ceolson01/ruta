import RutaCore
import SwiftUI

/// A menu item that performs one `RutaCommand` and shows its hotkey.
///
/// Reads the action and the hotkey catalog from the environment, so a section
/// only says which command it wants.
struct CommandMenuItem: View {
    @Environment(\.performCommand) private var performCommand
    @Environment(HotkeyCatalog.self) private var hotkeyCatalog

    /// The command to perform.
    let command: RutaCommand
    /// Replaces the command's own title, for items that add detail such as a count.
    var title: String?

    var body: some View {
        HotkeyHintButton(
            title: title ?? command.title, symbolName: command.symbolName,
            hotkey: hotkeyCatalog.entry(for: .command(command))?.name
        ) {
            performCommand(command)
        }
    }
}
