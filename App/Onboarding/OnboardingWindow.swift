import AppKit
import KeyboardShortcuts
import RutaCore
import RutaFeatures
import SwiftUI

/// The content of the onboarding window: ``AccessibilityOnboardingView``
/// connected to the live access level and the real actions.
///
/// It follows ``AccessibilityStatus`` from the environment, so the steps
/// change the moment the user grants access in System Settings, and say so
/// the moment a change there misses Ruta (allowing Ruta instead of Ruta Dev,
/// say). The window
/// floats above other apps' windows (see `RutaApp`) and stands beside System
/// Settings: when it opens, if System Settings is already on screen, and
/// after "Open System Settings". So the steps stay in view while the user
/// follows them. Once Ruta is ready, it offers "Open at login", connected
/// to the live ``LaunchAtLogin`` setting.
struct OnboardingWindow: View {
    /// The ID of the `Window` scene that shows this view.
    static let sceneID = "onboarding"

    @Environment(AccessibilityStatus.self) private var status
    @Environment(HotkeyCatalog.self) private var hotkeys
    @Environment(LaunchAtLogin.self) private var launchAtLogin
    @Environment(\.appName) private var appName
    @Environment(\.openAccessibilitySettings) private var openAccessibilitySettings
    @Environment(\.moveBesideSystemSettings) private var moveBesideSystemSettings
    @Environment(\.dismissWindow) private var dismissWindow
    /// The window this view is in, for moving it beside System Settings.
    @State private var hostWindow = WindowReference()

    var body: some View {
        AccessibilityOnboardingView(
            access: status.access,
            missedChange: status.settingsChangeMissedRuta,
            appName: appName,
            arrangeKeys: arrangeEveryWindowKeys,
            launchAtLogin: LaunchAtLoginChoice(launchAtLogin),
            copyAppPath: Self.appPathToPaste.map { path in { Self.copy(path) } },
            onOpenSettings: { openAccessibilitySettings(movingBeside: hostWindow.window) },
            onDone: { dismissWindow(id: Self.sceneID) }
        )
        .background(
            WindowReader {
                hostWindow.window = $0
            } onFirstShow: { window in
                // It floats, so opened over System Settings (the user may be
                // halfway through) it could cover the very dialog they're in.
                if status.access != .allApps {
                    moveBesideSystemSettings(window)
                }
            }
        )
        // Shown at launch, Ruta isn't active yet, so the window would open
        // behind the frontmost app's windows.
        .onAppear { NSApp.activate() }
        // The checkbox follows Login Items, which the user can change in
        // System Settings while this window is open.
        .refreshesLaunchAtLogin(launchAtLogin)
        // Access arrives while the user is in System Settings. Coming
        // forward shows them it worked, and puts Done under Return. macOS
        // may refuse to activate an app in the background, so the window
        // also orders itself front, and keeps floating until it's been seen.
        .onChange(of: status.access) { _, access in
            guard access == .allApps, let window = hostWindow.window else { return }
            NSApp.activate()
            window.orderFrontRegardless()
            window.makeKey()
        }
        // Once the user has been to Ruta and moved on, there's nothing left
        // to follow, so the window stops floating over other apps.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            guard status.access == .allApps else { return }
            hostWindow.window?.level = .normal
        }
        // The window already floats beside System Settings, where the user
        // can see it change. VoiceOver users hear it.
        .onChange(of: status.settingsChangeMissedRuta) { _, missed in
            guard missed else { return }
            AccessibilityNotification.Announcement("\(appName) still isn't allowed. Check the name in the list.")
                .post()
        }
    }

    /// The keys of the "Tile All Visible" hotkey, taught once Ruta is ready.
    /// Read when the view updates, which is often enough here: onboarding
    /// shows briefly, and a rebinding then is unlikely.
    private var arrangeEveryWindowKeys: [String] {
        guard let entry = hotkeys.entry(for: .command(.tile(.allVisible))),
            let shortcut = KeyboardShortcuts.getShortcut(for: entry.name)
        else { return [] }
        return KeyCaps.keys(of: shortcut)
    }

    /// Ruta's own path, when the + picker in System Settings won't show it:
    /// the picker opens in Applications, and doesn't list a copy run from
    /// elsewhere (Downloads, or a build folder). Nil when Ruta is in
    /// Applications, where `make run` and `make install` put it.
    private static var appPathToPaste: String? {
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        return path.hasPrefix("/Applications/") ? nil : path
    }

    /// Puts `path` on the clipboard, for pasting into Go to Folder.
    private static func copy(_ path: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }
}

#Preview("No access") {
    OnboardingWindow()
        .previewEnvironment(access: .none)
}

#Preview("Some apps") {
    OnboardingWindow()
        .previewEnvironment(access: .someApps)
}

#Preview("All apps") {
    OnboardingWindow()
        .previewEnvironment(access: .allApps)
}
