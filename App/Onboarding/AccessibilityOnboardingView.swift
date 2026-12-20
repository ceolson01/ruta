import AppKit
import RutaCore
import RutaFeatures
import SwiftUI

/// Gets Ruta its Accessibility access: says why in one line, then shows each
/// step in System Settings as a small drawing with a short instruction.
///
/// macOS 27.3 lets people allow Accessibility per app, so "trusted or not" is
/// not enough: `access` has three states, each with its own steps.
/// - **None:** from 27.3 Ruta can't add itself to the list (see
///   `AccessibilityTrustAPI.showPrompt`), so the user adds it with +. macOS
///   then asks whether it may control every app ("Override System
///   Protections") or chosen ones, and for every app shows a red sheet to
///   review, which ``OnboardingPrivacyNote`` prepares them for. Before 27.3
///   Ruta is already in the list, and the user turns it on.
/// - **None, after a change that missed Ruta:** System Settings changed but
///   Ruta still has no access, most often because the user allowed a
///   different app (Ruta instead of Ruta Dev). The window says so, names the
///   app to look for, and keeps the steps, so nothing looks unchanged.
/// - **Some apps:** the user chose specific apps; one step widens it.
/// - **All apps:** done. The window says so, teaches one shortcut, offers to
///   open Ruta at login, and keeps a way back to System Settings.
///
/// The view takes plain inputs and closures, so previews can show every
/// state on any macOS; ``OnboardingWindow`` connects the live ones.
struct AccessibilityOnboardingView: View {
    /// How much Accessibility access Ruta has right now.
    let access: AccessibilityAccess
    /// Whether a change in System Settings just missed Ruta (see
    /// `AccessibilityStatus.settingsChangeMissedRuta`). Only matters while
    /// `access` is `.none`.
    var missedChange = false
    /// The name to look for in System Settings ("Ruta Dev" in Debug builds).
    var appName = "Ruta"
    /// Ruta's icon, at the top and in the drawings of the list.
    var appIcon = Image(nsImage: NSApp.applicationIconImage)
    /// The icon Ruta shows in the menu bar, labelled for VoiceOver.
    var menuBarIcon = Image("MenuBarIcon", label: Text("Ruta's icon"))
    /// The keys of the shortcut that arranges every window, taught once Ruta
    /// is ready. Empty when the user has removed it; the tip is left out.
    var arrangeKeys: [String] = []
    /// The "Open at login" checkbox offered once Ruta is ready, so the first
    /// run can set it without a visit to Settings. Nil leaves it out.
    var launchAtLogin: LaunchAtLoginChoice?
    /// Copies the path of Ruta's app for the + picker's Go to Folder (⇧⌘G).
    /// Set only when Ruta isn't in Applications, where the picker opens.
    var copyAppPath: (() -> Void)?
    /// Whether macOS allows Accessibility per app (27.3 and later), which
    /// changes the steps for `.none`.
    var hasPerAppAccess = Self.systemHasPerAppAccess
    /// Opens the Accessibility pane in System Settings.
    let onOpenSettings: () -> Void
    /// Closes the window.
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatusIcon(appIcon: appIcon, stage: stage)
                .padding(.bottom, Theme.Spacing.md)

            Text(headline)
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.text)

            line
                .font(Theme.Typography.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Theme.Spacing.xxs)

            steps
                .padding(.top, Theme.Spacing.lg)

            if access != .allApps {
                OnboardingPrivacyNote(expectsWarnings: hasPerAppAccess)
                    .padding(.top, Theme.Spacing.sm)
            }

            // Below the shortcut and away from Done: an option, not a step.
            if stage == .ready, let launchAtLogin {
                LaunchAtLoginCheckbox(choice: launchAtLogin, appName: appName)
                    .padding(.top, Theme.Spacing.md)
            }

            actions
                .padding(.top, Theme.Spacing.lg)
        }
        .padding(Theme.Spacing.xl)
        .frame(width: width, alignment: .leading)
        .background(Theme.background)
        .tint(Theme.accent)
        // Each stage swaps the content and resizes the window; with Reduce
        // Motion the change is immediate.
        .animation(reduceMotion ? nil : .smooth, value: stage)
    }

    /// Which of the window's states to show.
    private var stage: Stage {
        switch access {
        case .none: missedChange ? .missed : .needsAccess
        case .someApps: .someApps
        case .allApps: .ready
        }
    }

    /// Wide enough for three step cards side by side when there are three,
    /// otherwise narrower, so the other states don't sit in empty space.
    /// The window follows its content's size, so it resizes when access
    /// changes.
    private var width: CGFloat {
        access == .none && hasPerAppAccess ? 720 : 520
    }

    /// Whether this Mac runs macOS 27.3 or later.
    static var systemHasPerAppAccess: Bool {
        if #available(macOS 27.3, *) { true } else { false }
    }

    // MARK: Copy

    /// The state in a few words. A missed change names the app, since the
    /// name is what most often went wrong.
    private var headline: String {
        switch stage {
        case .needsAccess: "Let Ruta arrange your windows"
        case .missed: "\(appName) still isn't allowed"
        case .someApps: "Let Ruta arrange every window"
        case .ready: "Ruta is ready"
        }
    }

    /// What's needed and why, in one line. The steps say how.
    private var line: Text {
        switch stage {
        case .needsAccess: Text("Ruta moves other apps' windows, so macOS needs your OK first.")
        case .missed: Text("System Settings changed, but not for \(appName). Check the name, then try again.")
        case .someApps: Text("Right now Ruta only arranges the apps you picked.")
        // Lowered a little: the icon is taller than the text's capitals.
        case .ready: Text("Find it in the menu bar \(Text(menuBarIcon).baselineOffset(-2))")
        }
    }

    // MARK: Steps

    @ViewBuilder
    private var steps: some View {
        switch access {
        case .none where hasPerAppAccess:
            // Fixing the row's height lets the cards stretch to the tallest.
            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                addStep
                // "Click", not "Choose": the dialog's default button is
                // Choose Apps, the one not to pick.
                overrideStep(
                    number: 2, instruction: Text("Click **Override System Protections**"),
                    note: Text("It's on the left."))
                reviewStep(number: 3)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .none:
            OnboardingStepCard(number: nil, instruction: Text("Turn on **\(appName)**")) {
                SwitchOnIllustration(appName: appName, appIcon: appIcon)
            }
        case .someApps:
            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                overrideStep(
                    number: 1, instruction: Text("Switch \(appName) to **Override System Protections**"), note: nil)
                reviewStep(number: 2)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .allApps:
            if !arrangeKeys.isEmpty {
                tryItCard
            }
        }
    }

    /// Step 1 from macOS 27.3: add Ruta to the list with +. When Ruta isn't
    /// in Applications, the picker won't show it, so the card explains Go to
    /// Folder and offers the path. After a missed change it stresses the
    /// name, and says how to replace an entry that's there but not working
    /// (one left from a copy signed differently, say).
    private var addStep: some View {
        OnboardingStepCard(
            number: 1,
            instruction: stage == .missed
                ? Text("Click **+** and choose **\(appName)**") : Text("Click **+** and choose \(appName)"),
            note: addStepNote
        ) {
            AddToListIllustration(appName: appName, appIcon: appIcon)
        } accessory: {
            if let copyAppPath {
                Button("Copy Path", action: copyAppPath)
                    .buttonStyle(.link)
                    .font(Theme.Typography.caption)
            }
        }
    }

    /// The note under step 1, if it needs one: finding Ruta comes first,
    /// since without it nothing else helps.
    private var addStepNote: Text? {
        if copyAppPath != nil {
            Text("Not in Applications, so press ⇧⌘G in the file chooser and paste its path.")
        } else if stage == .missed {
            Text("Already in the list? Remove it with **−** first.")
        } else {
            nil
        }
    }

    /// Clicking "Override System Protections" in macOS's dialog, which
    /// highlights Choose Apps instead, so the note can say where it is.
    private func overrideStep(number: Int, instruction: Text, note: Text?) -> some View {
        OnboardingStepCard(number: number, instruction: instruction, note: note) {
            OverrideIllustration(appIcon: appIcon)
        }
    }

    /// The red review sheet: an OK for each kind of access, then Allow,
    /// then Touch ID or the password. ``OnboardingPrivacyNote`` says ahead
    /// of time why it looks the way it does.
    private func reviewStep(number: Int) -> some View {
        OnboardingStepCard(
            number: number,
            instruction: Text("Click each **OK**, then **Allow**"),
            note: Text("Last, confirm with Touch ID or your password.")
        ) {
            ReviewSheetIllustration()
        }
    }

    /// Once Ruta is ready: the one shortcut worth trying first.
    private var tryItCard: some View {
        HStack(spacing: Theme.Spacing.sm) {
            KeyCaps(keys: arrangeKeys)
            Text("Arrange every window")
                .font(.callout)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.sm)
        .background(Theme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    /// One primary action per state; "Not Now" only where Ruta already
    /// works. Once Ruta is ready, System Settings stays a click away, at
    /// the leading edge where a secondary action goes on the Mac.
    @ViewBuilder
    private var actions: some View {
        HStack {
            switch stage {
            case .needsAccess, .missed:
                Spacer()
                primaryButton("Open System Settings", action: onOpenSettings)
            case .someApps:
                Spacer()
                Button("Not Now", action: onDone)
                    .keyboardShortcut(.cancelAction)
                primaryButton("Open System Settings", action: onOpenSettings)
            case .ready:
                Button("Open System Settings", action: onOpenSettings)
                Spacer()
                primaryButton("Done", action: onDone)
            }
        }
        .controlSize(.large)
    }

    /// The state's main button, filled with the accent. Only this button
    /// takes `accentFill`: a plain button's label would take the tint too,
    /// and the deeper blue is too dark for text in dark mode.
    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.borderedProminent)
            .tint(Theme.accentFill)
            .keyboardShortcut(.defaultAction)
    }
}

/// The states the window shows: the three access levels, with "none" split
/// in two by whether a change in System Settings just missed Ruta.
private enum Stage: Equatable {
    /// No access, and nothing tried yet (or nothing that missed).
    case needsAccess
    /// No access, after a change in System Settings that missed Ruta.
    case missed
    /// Access to the apps the user picked.
    case someApps
    /// Access to every app.
    case ready
}

/// Ruta's icon with a badge for the state: locked, needs another look,
/// partly open, or done. The badge changes with a symbol transition.
private struct StatusIcon: View {
    let appIcon: Image
    let stage: Stage

    var body: some View {
        appIcon
            .resizable()
            .interpolation(.high)
            .frame(width: 56, height: 56)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22, height: 22)
                    .background(color, in: Circle())
                    // A ring in the window's colour sets the badge off the icon.
                    .padding(2)
                    .background(Theme.background, in: Circle())
                    .offset(x: 6, y: 6)
            }
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch stage {
        case .needsAccess: "lock.fill"
        case .missed: "exclamationmark"
        case .someApps: "lock.open.fill"
        case .ready: "checkmark"
        }
    }

    private var color: Color {
        switch stage {
        case .needsAccess, .someApps: Theme.accentFill
        case .missed: Theme.caution
        case .ready: Theme.secondaryAccent
        }
    }
}

#Preview("No access") {
    AccessibilityOnboardingView(access: .none, onOpenSettings: {}, onDone: {})
}

#Preview("No access, development build") {
    AccessibilityOnboardingView(
        access: .none, appName: "Ruta Dev", copyAppPath: {}, onOpenSettings: {}, onDone: {})
}

#Preview("A change that missed Ruta Dev") {
    AccessibilityOnboardingView(
        access: .none, missedChange: true, appName: "Ruta Dev", onOpenSettings: {}, onDone: {})
}

#Preview("No access, before macOS 27.3") {
    AccessibilityOnboardingView(access: .none, hasPerAppAccess: false, onOpenSettings: {}, onDone: {})
}

#Preview("Some apps") {
    AccessibilityOnboardingView(access: .someApps, onOpenSettings: {}, onDone: {})
}

#Preview("All apps, dark") {
    AccessibilityOnboardingView(
        access: .allApps, arrangeKeys: ["⌃", "⌥", "W"],
        launchAtLogin: LaunchAtLoginChoice(isOn: .constant(false), state: .off, openLoginItems: {}),
        onOpenSettings: {}, onDone: {}
    )
    .preferredColorScheme(.dark)
}

#Preview("All apps, open at login needs approval") {
    AccessibilityOnboardingView(
        access: .allApps, arrangeKeys: ["⌃", "⌥", "W"],
        launchAtLogin: LaunchAtLoginChoice(isOn: .constant(true), state: .needsApproval, openLoginItems: {}),
        onOpenSettings: {}, onDone: {})
}
