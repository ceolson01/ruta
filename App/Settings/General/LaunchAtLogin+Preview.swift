import RutaCore
import RutaFeatures
import Synchronization

extension LaunchAtLogin {
    /// A setting that starts at `status`, for previews. Turning it on or off
    /// works, in memory; the Mac's login items are never touched.
    static func preview(_ status: LoginItemStatus = .notRegistered) -> LaunchAtLogin {
        LaunchAtLogin(loginItem: PreviewLoginItem(status: status))
    }
}

/// Login items held in memory: registering turns Ruta on, unregistering
/// turns it off, and nothing else ever changes them.
private nonisolated final class PreviewLoginItem: LoginItemManaging {
    private let current: Mutex<LoginItemStatus>

    init(status: LoginItemStatus) {
        current = Mutex(status)
    }

    var status: LoginItemStatus {
        current.withLock { $0 }
    }

    func register() async throws(LoginItemError) {
        current.withLock { $0 = .enabled }
    }

    func unregister() async throws(LoginItemError) {
        current.withLock { $0 = .notRegistered }
    }

    func openLoginItemsSettings() {}
}
