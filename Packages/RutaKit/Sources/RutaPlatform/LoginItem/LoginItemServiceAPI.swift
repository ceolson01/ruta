import ServiceManagement

/// The ServiceManagement calls behind launch at login: reading the main
/// app's status, registering and unregistering it, and opening Login Items
/// in System Settings.
///
/// ``MainAppLoginItem`` takes them as a value instead of calling them
/// directly, so tests can substitute fakes. A test must never call the real
/// ones: registering would change the Mac's login items.
struct LoginItemServiceAPI: Sendable {
    /// The main app's status, as the system reports it.
    var status: @Sendable () -> SMAppService.Status
    /// Registers the main app. Blocks while the system records it.
    var register: @Sendable () throws -> Void
    /// Unregisters the main app. The app keeps running.
    var unregister: @Sendable () async throws -> Void
    /// Opens System Settings at Login Items & Extensions.
    var openSettings: @Sendable () -> Void

    /// The real calls, for the app that's running (Ruta, or Ruta Dev in
    /// Debug builds: the system keeps one entry per bundle identifier).
    ///
    /// `SMAppService` isn't `Sendable`, so each call fetches `mainApp`
    /// itself rather than sharing one instance between threads.
    static let mainApp = LoginItemServiceAPI(
        status: { SMAppService.mainApp.status },
        register: { try SMAppService.mainApp.register() },
        // The asynchronous variant: the synchronous one blocks while the
        // system records the change, and this one doesn't need to.
        unregister: { try await SMAppService.mainApp.unregister() },
        openSettings: { SMAppService.openSystemSettingsLoginItems() }
    )
}
