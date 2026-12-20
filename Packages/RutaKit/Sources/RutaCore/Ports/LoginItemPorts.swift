/// Where Ruta stands in the system's login items: whether macOS opens it
/// when the user logs in.
///
/// The system's list is the source of truth. The user can change it in
/// System Settings at any time, so Ruta never stores its own copy.
public enum LoginItemStatus: Hashable, Sendable, CustomStringConvertible {
    /// Registered and allowed: macOS opens Ruta at login.
    case enabled
    /// Not registered, or unregistered since.
    case notRegistered
    /// Registered, but macOS won't open Ruta at login until the user allows
    /// it in System Settings > General > Login Items & Extensions. Also what
    /// the system reports after the user turns Ruta off there.
    case requiresApproval
    /// The system couldn't find Ruta's login item. macOS reports this for an
    /// app it has never registered, so it can be turned on like
    /// ``notRegistered``.
    case notFound

    /// Whether Ruta is in the login items at all, allowed or not.
    ///
    /// A switch for the setting shows this: an item awaiting approval is
    /// still on, just not yet allowed to open, and turning it off removes it.
    public var isRegistered: Bool {
        switch self {
        case .enabled, .requiresApproval: true
        case .notRegistered, .notFound: false
        }
    }

    /// A readable form for log lines, such as "requires approval".
    public var description: String {
        switch self {
        case .enabled: "enabled"
        case .notRegistered: "not registered"
        case .requiresApproval: "requires approval"
        case .notFound: "not found"
        }
    }
}

/// Why registering or unregistering Ruta as a login item failed.
public enum LoginItemError: Error, Hashable, Sendable {
    /// The user turned Ruta off in Login Items & Extensions. Only they can
    /// turn it back on, there.
    case requiresApproval
    /// macOS refused because the app's code signature doesn't meet its
    /// requirements, as with an unsigned build.
    case invalidSignature
    /// Any other failure. `code` is the system's error code; the adapter
    /// logs the full error.
    case failed(code: Int)
}

/// Ruta's entry in the system's login items, which decides whether macOS
/// opens Ruta when the user logs in.
public protocol LoginItemManaging: Sendable {
    /// Where Ruta stands right now. Read fresh on every access, because the
    /// user can change it in System Settings at any time. A quick question
    /// to the system, fine to ask on the main thread.
    var status: LoginItemStatus { get }

    /// Adds Ruta to the login items. Afterwards the status is ``LoginItemStatus/enabled``,
    /// or ``LoginItemStatus/requiresApproval`` when the user has to allow it.
    /// Registering when Ruta is already registered isn't an error.
    func register() async throws(LoginItemError)

    /// Removes Ruta from the login items, so macOS no longer opens it at
    /// login. Ruta keeps running. Unregistering when Ruta isn't registered
    /// isn't an error.
    func unregister() async throws(LoginItemError)

    /// Opens System Settings at Login Items & Extensions, where the user
    /// allows a login item that ``LoginItemStatus/requiresApproval``.
    func openLoginItemsSettings()
}
