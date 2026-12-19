import RutaCore
import SwiftUI

/// A labeled stepper for a distance in points, such as a gap.
///
/// The current value is shown next to the stepper because the stepper alone
/// shows only arrows.
struct PointsStepper: View {
    /// What the value is, as the row's label.
    let title: String
    /// The distance in points.
    @Binding var value: CGFloat
    /// The values the stepper allows. Pass a `RutaConfig.Limits` range so the
    /// UI and the config validation never disagree.
    let range: ClosedRange<CGFloat>

    var body: some View {
        LabeledContent(title) {
            Stepper(value: $value, in: range, step: 1) {
                Text("\(Double(value).formatted(.number.precision(.fractionLength(0...1)))) pt")
                    .monospacedDigit()
            }
        }
    }
}

#Preview("Points stepper") {
    @Previewable @State var gap: CGFloat = 8
    Form {
        PointsStepper(title: "Gap", value: $gap, range: RutaConfig.Limits.gap)
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
}
