import RutaCore
import RutaFeatures
import SwiftUI

/// The General tab's "Open at login" switch, with a line under it when
/// macOS wants the user's OK, when the user is back from Login Items, or
/// when a change didn't happen (see ``LaunchAtLoginNotice``).
///
/// The system's login items are the source of truth, so the section reads
/// them again when it appears and when the user comes back to Ruta, in case
/// they changed something in System Settings.
struct LaunchAtLoginSection: View {
    @Environment(LaunchAtLogin.self) private var launchAtLogin
    @Environment(\.appName) private var appName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section {
            Toggle("Open at login", isOn: launchAtLogin.isOnBinding)
                .refreshesLaunchAtLogin(launchAtLogin)
            // Only as a row of its own when there's something to say: an
            // empty view would still take a row in the form.
            if LaunchAtLoginNotice.message(for: launchAtLogin.state, appName: appName) != nil {
                LaunchAtLoginNotice(
                    state: launchAtLogin.state, appName: appName,
                    onOpenLoginItems: launchAtLogin.openLoginItemsSettings
                )
                .font(.callout)
            }
        }
        .announcesLaunchAtLoginNotice(for: launchAtLogin.state, appName: appName)
        // The line slides the rows below it; with Reduce Motion it just appears.
        .animation(reduceMotion ? nil : .smooth, value: launchAtLogin.state)
    }
}

#Preview("Off") {
    Form {
        LaunchAtLoginSection()
    }
    .formStyle(.grouped)
    .environment(LaunchAtLogin.preview(.notRegistered))
    .frame(width: Theme.settingsWidth)
}

#Preview("Needs approval") {
    Form {
        LaunchAtLoginSection()
    }
    .formStyle(.grouped)
    .environment(LaunchAtLogin.preview(.requiresApproval))
    .frame(width: Theme.settingsWidth)
}
