import AppKit
import RutaCore
import RutaFeatures
import RutaPlatform
import os

/// The composition root: the one place that creates Ruta's concrete
/// adapters and hands them to the use cases.
///
/// Everything else receives what it needs through its initializer, so
/// RutaFeatures only ever sees RutaCore's ports, tests swap in fakes, and
/// there are no singletons. `AppDelegate` creates one `AppEnvironment` when
/// the app starts, calls ``start()`` once it has finished launching, and
/// ``stop()`` then ``finishSaving()`` when it quits; `RutaApp` injects the
/// parts views use into every scene with `rutaEnvironment(_:)`.
///
/// ## Order matters
/// - The dispatcher starts only after the config has loaded, so no command
///   runs with the defaults when the user has a saved config. Commands
///   issued earlier, such as a `ruta://run` URL that launched the app, wait
///   in its queue.
/// - The hotkey catalog starts after the config has loaded too, so groups
///   that already exist aren't mistaken for new ones and given defaults.
/// - Drag-to-snap starts after the dispatcher and the config, so it never
///   watches the mouse for a moment on the default settings when the user
///   has turned Snap Areas off.
final class AppEnvironment {
    // MARK: Use cases and state, read by views

    /// The app's name as Finder and System Settings show it: "Ruta", or
    /// "Ruta Dev" for the development build.
    let appName: String
    /// The live config.
    let configuration: ConfigController
    /// The marked windows.
    let marks: MarkedWindows
    /// How much Accessibility access Ruta has, kept current.
    let accessibility: AccessibilityStatus
    /// Every hotkey, built-in and per group.
    let hotkeys: HotkeyCatalog
    /// Whether Ruta opens at login.
    let launchAtLogin: LaunchAtLogin
    /// Checks for a new version of Ruta and installs it.
    let softwareUpdate: SoftwareUpdate
    /// The "pick apps to tile" panel.
    let appPicker: AppPickerController
    /// Opens the Settings and onboarding windows from outside SwiftUI.
    let scenes: ScenePresenter
    /// Opens Accessibility settings and keeps onboarding beside them.
    let settingsCompanion: SystemSettingsCompanion
    /// Carries out URLs in Ruta's scheme.
    let urls: URLHandler
    #if DEBUG
        /// Writes the debug dump, for the `debug/dump` URL and the Debug menu.
        let debugDump: DebugDumpWriter
    #endif

    // MARK: Internals

    private let dispatcher: CommandDispatcher
    private let hotkeyListener: HotkeyListener
    private let feedback: CommandFeedback
    private let permissionMonitor: AccessibilityPermissionMonitor
    private let eventMonitor: SystemEventMonitor
    private let dragToSnap: DragToSnap
    private let snapPreview: SnapPreviewController
    private let logger = Logger.ruta(.app)

    /// Creates every adapter and use case. Nothing starts until ``start()``.
    ///
    /// - Parameter bundle: Supplies the app's name, which keeps the
    ///   development build's config file apart from the release build's, the
    ///   URL scheme, and the version and place on disk an update replaces.
    init(bundle: Bundle = .main) {
        let appName = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Ruta"
        let windowService = AXWindowService()
        let screens = AppKitScreenService()
        let permissionMonitor = AccessibilityPermissionMonitor()
        let eventMonitor = SystemEventMonitor(permissions: permissionMonitor)
        let configStore = FileConfigStore(fileURL: FileConfigStore.defaultFileURL(appName: appName))

        let configuration = ConfigController(store: configStore)
        let marks = MarkedWindows(events: eventMonitor)
        let dispatcher = CommandDispatcher(
            windows: windowService, mover: windowService, screens: screens, configuration: configuration,
            marks: marks)
        let hotkeys = HotkeyCatalog(configuration: configuration)
        let scenes = ScenePresenter()
        let appPicker = AppPickerController(
            windows: windowService, screens: screens, configuration: configuration, perform: dispatcher.submit)

        self.permissionMonitor = permissionMonitor
        self.eventMonitor = eventMonitor
        self.appName = appName
        self.configuration = configuration
        self.marks = marks
        let accessibility = AccessibilityStatus(permissions: permissionMonitor)
        self.accessibility = accessibility
        // Drag-to-snap hands drops, and windows dragged away getting their
        // size back, to the dispatcher, which also knows where Ruta left
        // each window and so whether it has a size to get back.
        let dragToSnap = DragToSnap(
            mouse: MouseEventMonitor(), windowsUnderPointer: WindowServerHitTest(), windows: windowService,
            screens: screens, events: eventMonitor, accessibility: accessibility, configuration: configuration,
            perform: { dispatcher.submit($0) },
            restoreSize: { dispatcher.restoreSize($0, isLatestPress: $1, answer: $2) },
            shouldRestoreSize: { dispatcher.shouldRestoreSize(for: $0, at: $1) })
        self.dragToSnap = dragToSnap
        self.snapPreview = SnapPreviewController(dragToSnap: dragToSnap)
        self.settingsCompanion = SystemSettingsCompanion(events: eventMonitor, accessibility: accessibility)
        self.dispatcher = dispatcher
        self.hotkeys = hotkeys
        self.launchAtLogin = LaunchAtLogin(loginItem: MainAppLoginItem())
        self.softwareUpdate = Self.softwareUpdate(for: bundle)
        self.scenes = scenes
        self.appPicker = appPicker
        self.feedback = CommandFeedback(dispatcher: dispatcher, scenes: scenes)
        self.hotkeyListener = HotkeyListener(catalog: hotkeys) { action in
            switch action {
            case .command(let command): dispatcher.submit(command)
            // The hotkey that opens the picker also closes it.
            case .toggleAppPicker: appPicker.toggle()
            }
        }

        let scheme = bundle.object(forInfoDictionaryKey: "RutaURLScheme") as? String
        #if DEBUG
            let debugDump = DebugDumpWriter(
                windows: windowService, screens: screens, permissions: permissionMonitor, marks: marks,
                dispatcher: dispatcher)
            self.debugDump = debugDump
            self.urls = URLHandler(scheme: scheme, perform: dispatcher.submit, dumpWindows: debugDump.requestDump)
        #else
            self.urls = URLHandler(scheme: scheme, perform: dispatcher.submit, dumpWindows: nil)
        #endif
    }

    /// The updater for the app in `bundle`.
    private static func softwareUpdate(for bundle: Bundle) -> SoftwareUpdate {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let feed = bundle.object(forInfoDictionaryKey: "RutaReleaseFeed") as? String
        let relauncher = AppRelauncher(app: bundle.bundleURL)
        return SoftwareUpdate(
            // Every build has a version (Config/Shared.xcconfig). Without
            // one, any release is newer.
            currentVersion: version.flatMap(AppVersion.init) ?? AppVersion(0, 0, 0),
            releases: GitHubReleases(feed: feed.flatMap(URL.init(string:))),
            installer: AppBundleUpdater(app: bundle.bundleURL),
            relaunch: {
                relauncher.openAfterQuit()
                // From the run loop, not straight from the update's task.
                // Quitting waits for the config to be saved, in a task on the
                // main queue, and that queue can't move on while this task,
                // which is on it too, is the one waiting.
                RunLoop.main.perform {
                    MainActor.assumeIsolated { NSApplication.shared.terminate(nil) }
                }
            })
    }

    /// Carries out `command`: queues it on the dispatcher, which runs
    /// commands one at a time. How it went arrives as feedback.
    func perform(_ command: RutaCommand) {
        dispatcher.submit(command)
    }

    /// Starts every monitor and use case. Call once, when the app has
    /// finished launching.
    func start() async {
        permissionMonitor.start()
        eventMonitor.start()
        accessibility.start()
        marks.start()
        feedback.start()
        await configuration.start()
        dispatcher.start()
        hotkeys.start()
        hotkeyListener.start()
        dragToSnap.start()
        snapPreview.start()
        logger.info("Ruta started")
    }

    /// Stops everything ``start()`` started, in reverse order. Call when the
    /// app is about to quit, then wait for ``finishSaving()``.
    ///
    /// No command runs after this, but a config save already asked for still
    /// happens. The config store itself isn't stopped: it's an actor, so
    /// stopping it would need a task that the quitting process never runs.
    /// Its file watches end with the process.
    func stop() {
        snapPreview.stop()
        dragToSnap.stop()
        hotkeyListener.stop()
        hotkeys.stop()
        dispatcher.stop()
        configuration.stop()
        feedback.stop()
        marks.stop()
        accessibility.stop()
        eventMonitor.stop()
        permissionMonitor.stop()
        logger.info("Ruta stopped")
    }

    /// Returns once every config change made so far is on disk. The app
    /// delegate waits for this before letting Ruta quit.
    func finishSaving() async {
        await configuration.finishSaving()
    }
}
