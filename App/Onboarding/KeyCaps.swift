import SwiftUI

/// A keyboard shortcut drawn as a row of keys, the way a keyboard shows it.
struct KeyCaps: View {
    /// One label per key, modifiers first: `["⌃", "⌥", "W"]`.
    let keys: [String]

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, key.count > 1 ? Theme.Spacing.xs : 0)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.Radius.small))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.small)
                            .strokeBorder(Theme.text.opacity(0.14))
                    }
                    // A hard one-point shadow under each key, like the
                    // lower edge of a real keycap.
                    .shadow(color: Theme.text.opacity(0.18), radius: 0, y: 1)
            }
        }
    }
}

#Preview("Key caps") {
    VStack(spacing: Theme.Spacing.md) {
        KeyCaps(keys: ["⌃", "⌥", "W"])
        KeyCaps(keys: ["⌃", "⌥", "⌘", "Space"])
    }
    .padding()
    .background(Theme.surface)
}
