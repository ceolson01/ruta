import KeyboardShortcuts
import RutaCore
import SwiftUI

/// A menu button with an action's diagram, that shows the hotkey bound to
/// the same action, if any.
///
/// Every action item in the menu goes through this, so a rebound shortcut
/// shows up everywhere without each section looking at the catalog itself.
/// KeyboardShortcuts' `globalKeyboardShortcut(_:)` only draws the hint: the
/// global hotkey itself is handled by `HotkeyListener`, so choosing the item
/// and pressing the keys do the same thing through the same path.
struct HotkeyHintButton: View {
    /// The button's label.
    let title: String
    /// The diagram shown beside the title.
    let icon: ActionIcon
    /// The hotkey to show beside the title; nil shows none.
    let hotkey: KeyboardShortcuts.Name?
    /// What choosing the item does.
    let action: () -> Void

    var body: some View {
        // A label with an image, which a menu turns into the item's image.
        // The image is a template, so the menu tints it like a symbol.
        let button = Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(icon)
            }
        }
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
    VStack(alignment: .leading) {
        HotkeyHintButton(
            title: "Left Half", icon: .snap(.leftHalf), hotkey: HotkeyCatalog.standardEntries.first?.name,
            action: {})
        HotkeyHintButton(title: "No Hotkey", icon: .markWindow, hotkey: nil, action: {})
    }
    .padding()
}
