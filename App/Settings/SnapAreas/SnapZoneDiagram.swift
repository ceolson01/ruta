import RutaCore
import SwiftUI

/// A diagram of a screen's edges and corners, each zone a toggle.
///
/// The zones sit where they are on the screen, so "top-left corner" needs no
/// explanation. The middle is the screen itself, and the bottom edge has no
/// zone.
///
/// A toggle reports the one zone it changed (``onToggle``) rather than
/// writing back the whole set. The config may make a change again on top of
/// the file once it has loaded, and "turn the left edge off" stays right
/// whatever the file holds, where "the zones are now X" would put back the
/// zones as they were before it loaded.
struct SnapZoneDiagram: View {
    /// The zones that snap.
    let enabledZones: Set<SnapZone>
    /// Called with a zone and whether it should now snap, when it's toggled.
    let onToggle: (SnapZone, _ isEnabled: Bool) -> Void

    var body: some View {
        Grid(horizontalSpacing: Theme.Spacing.xxs, verticalSpacing: Theme.Spacing.xxs) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        cell(row: row, column: column)
                    }
                }
            }
        }
        .padding(Theme.Spacing.xxs)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.Radius.standard))
        .frame(maxWidth: 360)
    }

    @ViewBuilder
    private func cell(row: Int, column: Int) -> some View {
        if let zone = SnapZone.at(row: row, column: column) {
            Toggle(zone.action.title, isOn: isEnabled(zone))
                .toggleStyle(ZoneToggleStyle(symbolName: zone.action.symbolName))
        } else {
            Color.clear.frame(height: 56)
        }
    }

    private func isEnabled(_ zone: SnapZone) -> Binding<Bool> {
        Binding(
            get: { enabledZones.contains(zone) },
            set: { isOn in onToggle(zone, isOn) })
    }
}

/// A tile that fills with the accent color when on, showing the zone's
/// symbol and the snap it performs.
private struct ZoneToggleStyle: ToggleStyle {
    /// The SF Symbol for the snap the zone performs.
    let symbolName: String

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            VStack(spacing: Theme.Spacing.xxs) {
                Image(systemName: symbolName)
                configuration.label
                    .font(Theme.Typography.caption)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(configuration.isOn ? Color.white : Theme.text)
            .background(
                configuration.isOn ? Theme.accent : Theme.background,
                in: .rect(cornerRadius: Theme.Radius.small))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

#Preview("Snap zone diagram") {
    @Previewable @State var zones: Set<SnapZone> = [.leftEdge, .topEdge, .topLeftCorner]
    SnapZoneDiagram(enabledZones: zones) { zone, isOn in
        if isOn { zones.insert(zone) } else { zones.remove(zone) }
    }
    .padding()
    .frame(width: Theme.settingsWidth)
}
