import KeyboardShortcuts
import SwiftUI

/// A menu button that shows the hotkey bound to the same action, if any.
///
/// Every command item in the menu goes through this, so a rebound shortcut
/// shows up everywhere without each section looking at the catalog itself.
/// KeyboardShortcuts' `globalKeyboardShortcut(_:)` only draws the hint: the
/// global hotkey itself is handled by `HotkeyListener`, so choosing the item
/// and pressing the keys do the same thing through the same path.
struct HotkeyHintButton: View {
    /// The button's label.
    let title: String
    /// The SF Symbol shown beside the title.
    let symbolName: String
    /// The hotkey to show beside the title; nil shows none.
    let hotkey: KeyboardShortcuts.Name?
    /// What choosing the item does.
    let action: () -> Void

    var body: some View {
        let button = Button(title, systemImage: symbolName, action: action)
        // Branches rather than a modifier with an optional: the shortcut
        // modifier needs a real name, and an `if` keeps the plain button
        // free of any shortcut machinery.
        if let hotkey {
            button.globalKeyboardShortcut(hotkey)
        } else {
            button
        }
    }
}

#Preview("With and without a hotkey") {
    VStack {
        HotkeyHintButton(
            title: "Left Half", symbolName: "rectangle.lefthalf.filled",
            hotkey: HotkeyCatalog.standardEntries.first?.name, action: {})
        HotkeyHintButton(title: "No Hotkey", symbolName: "pin", hotkey: nil, action: {})
    }
    .padding()
}
