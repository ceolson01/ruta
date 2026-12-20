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

/// The dialog macOS shows once Ruta is in the list, "Choose Apps for
/// "Ruta" to Control", drawn as it really looks: the icon and text on top,
/// then "Override System Protections" on the left and Cancel and the default
/// button, Choose Apps, on the right.
///
/// The step is the left button, which macOS draws plain while Choose Apps
/// gets the colour. So the drawing keeps that styling, with Choose Apps in
/// the user's own system accent colour as macOS draws it, and marks the left
/// button with a focus ring and the pointer instead. Drawing it as the
/// prominent one would send people looking for a blue "Override" button that
/// isn't there. Only the left button has its label: the row is too narrow
/// for all three, and its shape is enough to recognise the other two.
struct OverrideIllustration: View {
    /// Ruta's icon, at the top of the dialog.
    let appIcon: Image

    var body: some View {
        // As wide as a step card allows: the button row needs it.
        MiniWindow(width: 186) {
            VStack(spacing: 5) {
                appIcon
                    .resizable()
                    .frame(width: 16, height: 16)
                Capsule()
                    .fill(Theme.text.opacity(0.32))
                    .frame(width: 92, height: 5)
                    .padding(.top, 1)
                Capsule()
                    .fill(Theme.placeholder)
                    .frame(width: 128, height: 4)
                Capsule()
                    .fill(Theme.placeholder)
                    .frame(width: 104, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.xs)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            HStack(spacing: 4) {
                Text("Override System Protections")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 5)
                    .frame(height: 15)
                    .background(Theme.hairline, in: RoundedRectangle(cornerRadius: 4))
                    .markedAsTheStep(cornerRadius: 4)
                    .overlay(alignment: .bottomTrailing) {
                        PointerGlyph()
                            .offset(x: -8, y: 12)
                    }
                Spacer(minLength: 0)
                // Cancel, then Choose Apps: the default button, in the
                // system accent colour, quieter here than the step itself.
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.hairline)
                    .frame(width: 16, height: 15)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(nsColor: .controlAccentColor).opacity(0.55))
                    .frame(width: 24, height: 15)
            }
            .padding(.horizontal, Theme.Spacing.xs)
            .padding(.vertical, 6)
        }
    }
}

/// The sheet macOS shows after "Override System Protections": a red
/// warning sign, a row for each kind of access with its own OK button, and
/// "Allow System & App Protection Override" at the bottom left, which stays
/// off until every row is OK'd.
///
/// Drawn with macOS's own red, because that's what the user will see, and
/// the guide's note warns them it's coming. The OK buttons and the Allow
/// button are marked as the step; the pointer rests on the first OK. Three
/// rows stand for the sheet's five.
struct ReviewSheetIllustration: View {
    var body: some View {
        MiniWindow {
            Image(systemName: "exclamationmark.octagon.fill")
                .font(.system(size: 12))
                .foregroundStyle(.white, Color(nsColor: .systemRed))
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .padding(.bottom, Theme.Spacing.xxs)

            VStack(spacing: 3) {
                ReviewRow(hasPointer: true)
                ReviewRow()
                ReviewRow()
            }
            .padding(.horizontal, Theme.Spacing.xs)
            .padding(.bottom, 5)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            HStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.hairline)
                    .frame(width: 84, height: 13)
                    .markedAsTheStep(cornerRadius: 4)
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.hairline)
                    .frame(width: 22, height: 13)
            }
            .padding(.horizontal, Theme.Spacing.xs)
            .padding(.vertical, 4)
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
    /// The window's width. Fits a step card with room around it.
    var width: CGFloat = 176
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(width: width)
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

/// One kind of access in the review sheet: a lock, its name and
/// description as blank lines, and its OK button in macOS's red.
private struct ReviewRow: View {
    /// Whether the pointer rests on this row's OK button.
    var hasPointer = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.fill")
                .font(.system(size: 6))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Capsule()
                    .fill(Theme.text.opacity(0.28))
                    .frame(width: 54, height: 3.5)
                Capsule()
                    .fill(Theme.placeholder)
                    .frame(width: 78, height: 3)
            }
            Spacer(minLength: 0)
            Text("OK")
                .font(.system(size: 6.5, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemRed))
                .frame(width: 20, height: 11)
                .background(Theme.hairline, in: RoundedRectangle(cornerRadius: 3))
                .markedAsTheStep(cornerRadius: 3)
                .overlay(alignment: .bottomTrailing) {
                    if hasPointer {
                        PointerGlyph()
                            .offset(x: 6, y: 10)
                    }
                }
        }
        .padding(3)
        .background(Theme.text.opacity(0.04), in: RoundedRectangle(cornerRadius: 4))
    }
}

extension View {
    /// Rings a control in the accent colour, like keyboard focus: the
    /// control the step is about. Used instead of restyling the control, so
    /// it still looks the way macOS draws it.
    fileprivate func markedAsTheStep(cornerRadius: CGFloat) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: cornerRadius + 1.5)
                .strokeBorder(Theme.accent, lineWidth: 1.5)
                .padding(-2.5)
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
        OverrideIllustration(appIcon: Image(systemName: "app.fill"))
        ReviewSheetIllustration()
        SwitchOnIllustration(appName: "Ruta", appIcon: Image(systemName: "app.fill"))
    }
    .padding()
    .background(Theme.surface)
}
