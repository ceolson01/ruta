import SwiftUI

// Small drawings of what the user does in System Settings.
//
// Drawn in Ruta's palette rather than taken from screenshots, so they follow
// light and dark mode, never show anyone's own apps or account, and still
// make sense when Apple restyles the pane. Each shows one step: the control
// to use is in the accent colour, and a pointer rests on it.

/// The Accessibility list just after Ruta was added with the + button under
/// it (macOS 27.3 and later).
struct AddToListIllustration: View {
    /// The name in the new row: "Ruta" or "Ruta Dev".
    let appName: String
    /// Ruta's icon, beside the name.
    let appIcon: Image

    var body: some View {
        MiniWindow {
            VStack(alignment: .leading, spacing: 5) {
                PlaceholderRow(textWidth: 64)
                PlaceholderRow(textWidth: 46)
                AppRow(appName: appName, appIcon: appIcon)
            }
            .padding(Theme.Spacing.xs)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.accentFill)
                    .frame(width: 18, height: 15)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        PointerGlyph()
                            .offset(x: 10, y: 11)
                    }
                Image(systemName: "minus")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 18, height: 15)
                Spacer(minLength: 0)
            }
            .padding(Theme.Spacing.xxs)
        }
    }
}

/// The choice macOS offers once Ruta is in the list, with "Override System
/// Protections" (control every app) picked over "Choose Apps".
struct OverrideIllustration: View {
    var body: some View {
        MiniWindow {
            VStack(spacing: 6) {
                Text("Override System Protections")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .background(Theme.accentFill, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(alignment: .bottomTrailing) {
                        PointerGlyph()
                            .offset(x: -14, y: 11)
                    }
                Text("Choose Apps")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .background(Theme.hairline, in: RoundedRectangle(cornerRadius: 5))
            }
            .padding(Theme.Spacing.sm)
        }
    }
}

/// Ruta in the Accessibility list with its switch on (before macOS 27.3,
/// when Ruta adds itself and the user only turns it on).
struct SwitchOnIllustration: View {
    /// The name in the row.
    let appName: String
    /// Ruta's icon, beside the name.
    let appIcon: Image

    var body: some View {
        MiniWindow {
            VStack(alignment: .leading, spacing: 5) {
                PlaceholderRow(textWidth: 64, isOn: false)
                AppRow(appName: appName, appIcon: appIcon) {
                    MiniSwitch(isOn: true)
                        .overlay(alignment: .bottomTrailing) {
                            PointerGlyph()
                                .offset(x: 8, y: 11)
                        }
                }
                PlaceholderRow(textWidth: 46, isOn: false)
            }
            .padding(Theme.Spacing.xs)
        }
    }
}

// MARK: - Parts

/// A small window: the frame every illustration is drawn in.
private struct MiniWindow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(width: 176)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.Radius.small))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .strokeBorder(Theme.hairline)
        }
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        .accessibilityHidden(true)
    }
}

/// Another app's row in the list: an icon and a name, both blank.
private struct PlaceholderRow: View {
    /// How long the blank name is.
    let textWidth: CGFloat
    /// The state of the row's switch; nil draws none.
    var isOn: Bool?

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.placeholder)
                .frame(width: 14, height: 14)
            Capsule()
                .fill(Theme.placeholder)
                .frame(width: textWidth, height: 5)
            Spacer(minLength: 0)
            if let isOn {
                MiniSwitch(isOn: isOn)
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
    }
}

/// Ruta's row in the list, highlighted, with something on its trailing edge.
private struct AppRow<Trailing: View>: View {
    let appName: String
    let appIcon: Image
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 6) {
            appIcon
                .resizable()
                .frame(width: 14, height: 14)
            Text(appName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
    }
}

extension AppRow where Trailing == EmptyView {
    init(appName: String, appIcon: Image) {
        self.init(appName: appName, appIcon: appIcon) { EmptyView() }
    }
}

/// A switch in the list, on or off.
private struct MiniSwitch: View {
    let isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Theme.accentFill : Theme.placeholder)
            .frame(width: 22, height: 13)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .padding(1.5)
            }
    }
}

/// The mouse pointer, resting on the control to click.
private struct PointerGlyph: View {
    var body: some View {
        Image(systemName: "cursorarrow")
            .font(.system(size: 13, weight: .regular))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.black, .white)
            .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
    }
}

extension Theme {
    /// Hairlines and quiet fills inside the illustrations.
    fileprivate static let hairline = Theme.text.opacity(0.12)
    /// Blank stand-ins for other apps' icons and names.
    fileprivate static let placeholder = Theme.text.opacity(0.14)
}

#Preview("Illustrations") {
    HStack(spacing: Theme.Spacing.md) {
        AddToListIllustration(appName: "Ruta Dev", appIcon: Image(systemName: "app.fill"))
        OverrideIllustration()
        SwitchOnIllustration(appName: "Ruta", appIcon: Image(systemName: "app.fill"))
    }
    .padding()
    .background(Theme.surface)
}
