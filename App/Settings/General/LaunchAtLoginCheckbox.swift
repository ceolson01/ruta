import RutaFeatures
import SwiftUI

/// What a view needs to offer "Open at login": the setting's state and how
/// to change it.
///
/// Plain values rather than the ``LaunchAtLogin`` model, so a view that
/// takes one (the onboarding window's) can be previewed in any state.
struct LaunchAtLoginChoice {
    /// The checkbox: shows whether Ruta opens at login, and changes it.
    var isOn: Binding<Bool>
    /// Whether there's more to say than the checkbox shows.
    var state: LaunchAtLogin.State
    /// Opens System Settings at Login Items & Extensions.
    var openLoginItems: () -> Void
}

extension LaunchAtLoginChoice {
    /// The live setting.
    init(_ launchAtLogin: LaunchAtLogin) {
        self.init(
            isOn: launchAtLogin.isOnBinding, state: launchAtLogin.state,
            openLoginItems: launchAtLogin.openLoginItemsSettings)
    }
}

/// A quiet "Open at login" checkbox, for the onboarding window once Ruta is
/// ready, so the first run can set it without a visit to Settings.
///
/// A checkbox rather than the switch Settings uses: in a window like this
/// one, a checkbox is the Mac's control for an option. It has the same
/// states as the switch: a line under it says when macOS wants the user's
/// OK, how a visit to Login Items went, or that the change didn't happen.
struct LaunchAtLoginCheckbox: View {
    let choice: LaunchAtLoginChoice
    /// The name Login Items shows ("Ruta Dev" in Debug builds).
    let appName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Toggle("Open at login", isOn: choice.isOn)
                .toggleStyle(.checkbox)
            LaunchAtLoginNotice(
                state: choice.state, appName: appName, onOpenLoginItems: choice.openLoginItems,
                buttonPlacement: .afterLine
            )
            .font(Theme.Typography.caption)
            .buttonStyle(.link)
        }
        .announcesLaunchAtLoginNotice(for: choice.state, appName: appName)
        // The line moves what's below it; with Reduce Motion it just appears.
        .animation(reduceMotion ? nil : .smooth, value: choice.state)
    }
}

#Preview("Off") {
    LaunchAtLoginCheckbox(
        choice: LaunchAtLoginChoice(isOn: .constant(false), state: .off, openLoginItems: {}), appName: "Ruta"
    )
    .padding()
    .frame(width: 456)
}

#Preview("Needs approval") {
    LaunchAtLoginCheckbox(
        choice: LaunchAtLoginChoice(isOn: .constant(true), state: .needsApproval, openLoginItems: {}),
        appName: "Ruta"
    )
    .padding()
    .frame(width: 456)
}

#Preview("Back from Login Items") {
    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        LaunchAtLoginCheckbox(
            choice: LaunchAtLoginChoice(isOn: .constant(true), state: .stillNeedsApproval, openLoginItems: {}),
            appName: "Ruta Dev"
        )
        LaunchAtLoginCheckbox(
            choice: LaunchAtLoginChoice(isOn: .constant(true), state: .allowed, openLoginItems: {}),
            appName: "Ruta Dev"
        )
    }
    .padding()
    .frame(width: 456)
}
