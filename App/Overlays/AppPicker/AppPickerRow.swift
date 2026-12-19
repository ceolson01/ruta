import AppKit
import RutaFeatures
import SwiftUI

/// One app in the picker's list: its check mark, icon, name and window
/// count.
///
/// A checked app shows its place in the check order instead of a tick,
/// because that's the order its windows fill the grid. The highlighted row
/// (the one Space and Return act on) gets a tinted background.
struct AppPickerRow: View {
    let app: PickableApp
    let icon: NSImage
    /// Where the app comes in the check order, from 1, or nil when unchecked.
    let checkPosition: Int?
    let isHighlighted: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            CheckBadge(position: checkPosition)
            Image(nsImage: icon)
                .resizable()
                .frame(width: Self.iconSize, height: Self.iconSize)
            Text(app.name)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Spacer(minLength: Theme.Spacing.xs)
            Text("^[\(app.windowCount) window](inflect: true)")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.xxs)
        .background(
            isHighlighted ? Theme.accent.opacity(0.2) : .clear,
            in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
        )
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private static let iconSize: CGFloat = 28

    /// What VoiceOver reads after the name, such as "Checked, number 2,
    /// 3 windows".
    private var accessibilityValue: Text {
        let windows = Text("^[\(app.windowCount) window](inflect: true)")
        guard let checkPosition else { return Text("Not checked, \(windows)") }
        return Text("Checked, number \(checkPosition), \(windows)")
    }
}

/// The round check mark at the start of a row: an empty ring when
/// unchecked, a filled circle with the app's place in the check order when
/// checked.
private struct CheckBadge: View {
    let position: Int?

    var body: some View {
        ZStack {
            if let position {
                Circle().fill(Theme.accent)
                Text(position, format: .number)
                    .font(Theme.Typography.caption.bold())
                    // The page colour reads well on the accent in both
                    // light and dark mode, where white wouldn't in dark.
                    .foregroundStyle(Theme.background)
            } else {
                Circle().strokeBorder(.secondary, lineWidth: 1.5)
            }
        }
        .frame(width: 20, height: 20)
    }
}

#Preview("Rows", traits: .sizeThatFitsLayout) {
    let icons = AppIconProvider()
    // Checked second; checked first and highlighted; not checked.
    let states: [(checkPosition: Int?, isHighlighted: Bool)] = [(2, false), (1, true), (nil, false)]
    VStack(spacing: Theme.Spacing.xxs) {
        ForEach(Array(zip(PickableApp.samples, states)), id: \.0.id) { app, state in
            AppPickerRow(
                app: app, icon: icons.icon(forBundleID: app.bundleID), checkPosition: state.checkPosition,
                isHighlighted: state.isHighlighted)
        }
    }
    .frame(width: 400)
    .padding()
}
