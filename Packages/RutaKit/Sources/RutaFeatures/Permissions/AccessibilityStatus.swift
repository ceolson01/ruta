import Observation
import RutaCore

/// How much Accessibility access Ruta has, kept current for the UI.
///
/// Onboarding and Settings show ``access`` and react the moment the user
/// flips the switch in System Settings: the value comes from
/// ``AccessibilityAuthorizing/accessChanges()``, which reports each change as
/// it's noticed. Nothing checks on a schedule.
///
/// Commands don't consult this. They ask the ports, which report missing
/// access as they read (``CommandOutcome/needsAccessibility``), so a command
/// never acts on a stale value.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when done; both are
/// idempotent.
@Observable
public final class AccessibilityStatus {
    /// The current access level.
    public private(set) var access: AccessibilityAccess

    @ObservationIgnored private let permissions: any AccessibilityAuthorizing
    /// Follows `permissions.accessChanges()` while started.
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// A status that follows `permissions` once started. Until then it holds
    /// the access level at the moment it was created.
    public init(permissions: any AccessibilityAuthorizing) {
        self.permissions = permissions
        access = permissions.access
    }

    /// Stops following changes, so a released instance leaves no task behind.
    isolated deinit {
        updates?.cancel()
    }

    /// Starts following access changes. Does nothing if already started.
    public func start() {
        guard updates == nil else { return }
        // Subscribed here, not in the task, so a change right after start()
        // can't be missed. The stream yields the current level first.
        let changes = permissions.accessChanges()
        updates = Task { [weak self] in
            for await access in changes {
                // A value buffered before stop() must not land after it.
                guard !Task.isCancelled else { return }
                self?.access = access
            }
        }
    }

    /// Stops following access changes. ``access`` keeps its last value.
    public func stop() {
        updates?.cancel()
        updates = nil
    }

    /// Asks the system to prompt the user, where it allows that (see
    /// ``AccessibilityAuthorizing/requestAccess()``). The change, if the user
    /// makes it, arrives through ``access``.
    public func requestAccess() {
        permissions.requestAccess()
    }
}
