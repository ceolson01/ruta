import AppKit
import RutaCore
import RutaFeatures
import os

/// Shows the "pick apps to tile" panel: a keyboard-driven checklist of
/// running apps that tiles the chosen ones together with
/// ``TileScope/apps(bundleIDs:)``.
///
/// ## The parts
/// - ``AppPickerModel`` holds the picker's state and rules, and
///   ``PickableApp`` turns windows into its rows. Both live in RutaFeatures,
///   free of AppKit, where they're unit-tested.
/// - ``AppPickerView`` draws the model. Its buttons call back here through
///   ``AppPickerActions``.
/// - ``AppPickerPanel`` is the window. It shows over the user's app without
///   activating Ruta and hands the picker's keys to ``handle(_:in:)``.
/// - This controller opens and closes the panel, reads the windows once per
///   opening, and carries out what the user chose: a tile command through
///   `perform`, or a new group through the config.
///
/// ## Opening
/// The panel opens centered on the display with the focused window, so
/// ``show()`` first asks Accessibility for that window, a quick question to
/// one app, and shows the panel once it has the answer. Then it reads every
/// eligible window, which asks every app and takes longer, while the panel
/// shows that it's loading. Nothing is cached: each opening reads the
/// windows fresh.
///
/// ## Which windows
/// The tile command acts on one display (``TargetDisplayRule``), so the
/// picker lists and counts only the windows on that display, applying the
/// same rule to the focused window it read when opening and the displays
/// it reads with the windows. A row's count is then exactly what tiling it
/// moves.
///
/// ## Closing
/// Escape once the filter is empty, the picker's hotkey (``toggle()``),
/// tiling, or clicking anywhere outside the panel closes it. Saving a group
/// doesn't. The panel never activated Ruta, so the app the user was in is
/// still the active app and gets key focus back the moment the panel is
/// ordered out. The checked apps are remembered, in memory, and checked
/// again the next time the picker opens.
final class AppPickerController {
    /// Where the picker is in its life.
    private enum Phase {
        case closed
        /// Waiting for the focused window, to know which display to open on.
        case opening
        /// On screen, showing this model.
        case open(AppPickerModel)
    }

    /// Lists the windows, and so the apps, to pick from.
    private let windows: any WindowProviding
    /// Reads the displays, to find the one tiling will act on.
    private let screens: any ScreenProviding
    /// Supplies the ignored apps and saves new groups.
    private let configuration: ConfigController
    /// Runs the tile command for the picked apps.
    private let perform: @MainActor (RutaCommand) -> Void

    private var phase = Phase.closed
    /// The apps checked when the picker last closed.
    private var lastCheckedIDs: [PickableApp.ID] = []
    /// Made on first use and kept, not made per opening: the panel closes
    /// from inside its own `resignKey()`, and releasing a window while
    /// AppKit is still calling it isn't safe. Each opening gives it fresh
    /// content instead.
    private lazy var panel = makePanel()
    private let logger = Logger.ruta(.app)

    /// - Parameters:
    ///   - windows: Lists the running apps.
    ///   - screens: Reads the displays.
    ///   - configuration: The live config.
    ///   - perform: Runs the command the picker produces.
    init(
        windows: any WindowProviding, screens: any ScreenProviding, configuration: ConfigController,
        perform: @escaping @MainActor (RutaCommand) -> Void
    ) {
        self.windows = windows
        self.screens = screens
        self.configuration = configuration
        self.perform = perform
    }

    /// Shows the picker when it's closed, and closes it when it's open: what
    /// the picker's hotkey does, so the same key that summoned it sends it
    /// away, as with Spotlight.
    func toggle() {
        if case .open = phase {
            close()
        } else {
            show()
        }
    }

    /// Shows the picker, or brings it to the front.
    func show() {
        switch phase {
        case .open:
            panel.makeKeyAndOrderFront(nil)
        case .opening:
            break  // Already on its way.
        case .closed:
            phase = .opening
            let windows = windows
            Task { [weak self] in
                // Without access, or when the app refuses, there's simply no
                // focused window to go by, and the mouse decides instead.
                let focusedWindowFrame = try? await windows.focusedWindow()?.frame
                self?.open(onFocusedWindowFrame: focusedWindowFrame)
            }
        }
    }

    // MARK: Opening and closing

    /// Shows a fresh picker on the display with the focused window, then
    /// reads the windows into it.
    private func open(onFocusedWindowFrame focusedWindowFrame: CGRect?) {
        let model = AppPickerModel(checkedIDs: lastCheckedIDs)
        phase = .open(model)
        let actions = AppPickerActions(
            tile: { [weak self] in self?.tile() },
            saveGroup: { [weak self] in self?.saveGroup() })
        panel.present(
            AppPickerView(model: model, actions: actions),
            on: AppPickerPlacement.screen(forFocusedWindowFrame: focusedWindowFrame))

        // Not cancelled if the picker closes first: Accessibility reads
        // can't be interrupted, and filling a model nobody shows is harmless.
        let windows = windows
        let screens = screens
        let ignored = Set(configuration.config.ignoredBundleIDs)
        Task { [weak self] in
            let display = await Self.loadApps(
                into: model, from: windows, on: screens, focusedWindowFrame: focusedWindowFrame, ignoring: ignored)
            // With a focused window the panel already sits on its display.
            if focusedWindowFrame == nil, let display {
                self?.moveIfStillOpen(model, to: display)
            }
        }
    }

    /// Moves the picker showing `model` to `display`, unless it was closed
    /// or reopened while the windows were being read.
    private func moveIfStillOpen(_ model: AppPickerModel, to display: Display) {
        guard case .open(let shown) = phase, shown === model,
            let screen = AppPickerPlacement.screen(showing: display)
        else { return }
        panel.center(on: screen)
    }

    /// Reads the eligible windows and the displays once and offers the apps
    /// with windows on the display tiling will act on, or shows that access
    /// is missing. Returns that display, if there is one.
    ///
    /// - Parameter focusedWindowFrame: The focused window's frame, read when
    ///   the picker opened. The picker never activates Ruta, so it's still
    ///   the focused window when the tile command runs.
    private static func loadApps(
        into model: AppPickerModel, from windows: any WindowProviding, on screens: any ScreenProviding,
        focusedWindowFrame: CGRect?, ignoring ignored: Set<String>
    ) async -> Display? {
        do {
            let found = try await windows.eligibleWindows(ownedBy: nil)
            let rule = TargetDisplayRule(layout: await screens.currentLayout(), focusedWindowFrame: focusedWindowFrame)
            model.showApps(PickableApp.apps(owning: found, ignoring: ignored, on: rule))
            return rule.targetDisplay(for: PickableApp.offered(found, ignoring: ignored))
        } catch {
            // Only `.accessibilityNotTrusted` comes from this query: apps
            // that refuse Ruta are left out of the list instead.
            model.showAccessMissing()
            return nil
        }
    }

    /// Hides the picker and remembers its checks. Does nothing when it's
    /// already closed, so closing twice is harmless: ordering the panel out
    /// makes it resign key, which asks to close again.
    private func close() {
        guard case .open(let model) = phase else { return }
        phase = .closed
        lastCheckedIDs = model.checkedIDs
        panel.orderOut(nil)
    }

    // MARK: Actions

    /// Carries out one of the picker's keys, pressed while `focus` had
    /// keyboard focus. Returns false to let the view with focus have it
    /// instead.
    private func handle(_ key: AppPickerKey, in focus: AppPickerFocus) -> Bool {
        guard case .open(let model) = phase else { return false }
        switch model.press(key, in: focus) {
        case .passThrough: return false
        case .handled: break
        case .tile: tile()
        case .saveGroup: saveGroup()
        case .close: close()
        }
        return true
    }

    /// Closes the picker and tiles the chosen apps, in the order they were
    /// checked.
    ///
    /// The panel goes first, so the user's window has key focus again before
    /// the dispatcher moves anything.
    private func tile() {
        guard case .open(let model) = phase else { return }
        let bundleIDs = model.appsToTile
        guard !bundleIDs.isEmpty else { return }
        close()
        perform(.tile(.apps(bundleIDs: bundleIDs)))
    }

    /// Saves the group being named. The picker stays open, so Return can
    /// tile the same apps right away.
    private func saveGroup() {
        guard case .open(let model) = phase, let group = model.finishNamingGroup() else { return }
        configuration.update { $0.groups.append(group) }
        logger.info(
            "Saved the group \(group.name, privacy: .private) with \(group.apps.count) apps from the app picker")
    }

    private func makePanel() -> AppPickerPanel {
        let panel = AppPickerPanel()
        panel.keyHandler = { [weak self] key, focus in
            self?.handle(key, in: focus) ?? false
        }
        panel.onResignKey = { [weak self] in
            self?.close()
        }
        return panel
    }
}
