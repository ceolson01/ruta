import SwiftUI

/// One step of onboarding: a drawing of it, a short instruction under it,
/// and an optional note.
///
/// Cards placed side by side stretch to the same height when their row
/// fixes its vertical size (see ``AccessibilityOnboardingView``).
struct OnboardingStepCard<Illustration: View, Accessory: View>: View {
    /// The step's number, or nil when it's the only step.
    let number: Int?
    /// What to do. Bold marks the name of the control, as System Settings
    /// shows it.
    let instruction: Text
    /// A quieter line under the instruction, if it needs one.
    var note: Text?
    /// The drawing of the step.
    @ViewBuilder let illustration: Illustration
    /// Something to act on under the note, such as a button.
    @ViewBuilder let accessory: Accessory

    /// The height every drawing is centred in: the tallest one's.
    private static var stageHeight: CGFloat { 112 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // A fixed stage, so instructions start at the same height in
            // cards side by side whatever their drawings' sizes.
            illustration
                .frame(maxWidth: .infinity)
                .frame(height: Self.stageHeight)

            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                if let number {
                    StepNumber(number: number)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    instruction
                        .font(.callout)
                        .foregroundStyle(Theme.text)
                    if let note {
                        note
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    accessory
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Spacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
        .accessibilityElement(children: .combine)
    }
}

extension OnboardingStepCard where Accessory == EmptyView {
    /// A step with nothing to act on in the card itself.
    init(number: Int?, instruction: Text, note: Text? = nil, @ViewBuilder illustration: () -> Illustration) {
        self.init(number: number, instruction: instruction, note: note, illustration: illustration) { EmptyView() }
    }
}

/// A step's number in a small accent circle.
private struct StepNumber: View {
    let number: Int

    var body: some View {
        Text(number, format: .number)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 17, height: 17)
            .background(Theme.accentFill, in: Circle())
    }
}

#Preview("Two steps") {
    HStack(alignment: .top, spacing: Theme.Spacing.sm) {
        OnboardingStepCard(number: 1, instruction: Text("Click **+** and choose Ruta")) {
            AddToListIllustration(appName: "Ruta", appIcon: Image(systemName: "app.fill"))
        }
        OnboardingStepCard(
            number: 2, instruction: Text("Click **Override System Protections**"),
            note: Text("It's on the left. Ruta only uses it to arrange windows.")
        ) {
            OverrideIllustration(appIcon: Image(systemName: "app.fill"))
        }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: 456)
    .padding()
    .background(Theme.background)
}
