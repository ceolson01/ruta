import SwiftUI

/// Tells the user, before they start, that macOS is about to warn them
/// about their data, and what Ruta actually does with the access.
///
/// From macOS 27.3 the grant ends in a red sheet saying the Mac "will not be
/// able to protect your data" from Ruta. Met without warning, that looks
/// like Ruta is up to something. Said first, in plain words, it's expected.
///
/// The note says Ruta doesn't *read or use* the data, not that it has no
/// access: the permission does grant access, and the sheet says so right
/// after. Each claim is true of the code, and must stay true:
/// - Ruta reads only window attributes: position, size, title, role,
///   minimized and focused state (`AXAttribute` in RutaPlatform). Nothing
///   inside windows.
/// - Its hotkeys are system hotkeys (KeyboardShortcuts), so it never sees
///   other typing.
/// - The only input it watches is the left mouse button
///   (`MouseEventMonitor` in RutaPlatform), and only while Snap Areas is on,
///   to see a window being dragged. Never the keyboard.
/// - It goes online only when the user checks for updates (`SoftwareUpdate` in
///   RutaFeatures), and sends nothing about them or their Mac.
/// Change the copy if any of that changes (see CLAUDE.md).
struct OnboardingPrivacyNote: View {
    /// Whether macOS will show its warnings first (27.3 and later). Without
    /// them, the note only says what Ruta does with the access.
    let expectsWarnings: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(Theme.secondaryAccent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(title)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.text)
                Text(message)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .padding(Theme.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.secondaryAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        expectsWarnings ? "Heads up: macOS will warn you about your data" : "What Ruta does with this"
    }

    private var message: String {
        let promise =
            "Ruta only looks at where your windows are, what they're called, and your clicks, to spot a window being dragged. "
            + "It never reads your messages, photos, files or typing, and it only goes online when you check for updates."
        guard expectsWarnings else { return promise }
        return "It warns about every app that arranges windows, because it has no narrower permission to give. "
            + promise
    }
}

#Preview("Before the warnings") {
    OnboardingPrivacyNote(expectsWarnings: true)
        .frame(width: 656)
        .padding()
        .background(Theme.background)
}

#Preview("Before macOS 27.3") {
    OnboardingPrivacyNote(expectsWarnings: false)
        .frame(width: 656)
        .padding()
        .background(Theme.background)
}
