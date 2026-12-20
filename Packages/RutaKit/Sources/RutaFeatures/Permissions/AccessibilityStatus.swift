import Observation
import RutaCore

/// How much Accessibility access Ruta has, kept current for the UI.
///
/// Onboarding and Settings show ``access`` and react the moment the user
/// flips the switch in System Settings: the value comes from
/// ``AccessibilityAuthorizing/accessChanges()``, which reports each change as
/// it's noticed. Nothing checks on a schedule.
///
/// It also notices a change in System Settings that *missed* Ruta
/// (``settingsChangeMissedRuta``), so onboarding can say so instead of
/// silently showing the same steps.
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

    /// Whether the user changed System Settings' Accessibility list, while
    /// Ruta had no access, without that giving Ruta any: most often they
    /// allowed a different app, such as another copy of Ruta.
    ///
    /// Only meaningful while ``access`` is `.none`. It clears whenever
    /// ``access`` changes, so a change that was merely reported late (see
    /// ``AccessibilityAuthorizing/settingsChangesThatMissedRuta()``) clears it
    /// as soon as it lands.
    public private(set) var settingsChangeMissedRuta = false

    @ObservationIgnored private let permissions: any AccessibilityAuthorizing
    /// Follow the two permission streams while started.
    @ObservationIgnored private var updates: [Task<Void, Never>] = []

    /// A status that follows `permissions` once started. Until then it holds
    /// the access level at the moment it was created.
    public init(permissions: any AccessibilityAuthorizing) {
        self.permissions = permissions
        access = permissions.access
    }

    /// Stops following changes, so a released instance leaves no task behind.
    isolated deinit {
        updates.forEach { $0.cancel() }
    }

    /// Starts following access changes. Does nothing if already started.
    public func start() {
        guard updates.isEmpty else { return }
        // Subscribed here, not in the tasks, so a change right after start()
        // can't be missed. The first stream yields the current level first.
        let changes = permissions.accessChanges()
        let missedChanges = permissions.settingsChangesThatMissedRuta()
        updates = [
            Task { [weak self] in
                for await access in changes {
                    // A value buffered before stop() must not land after it.
                    guard !Task.isCancelled else { return }
                    self?.update(access)
                }
            },
            Task { [weak self] in
                for await access in missedChanges {
                    guard !Task.isCancelled else { return }
                    self?.noteMissedChange(leaving: access)
                }
            },
        ]
    }

    /// Stops following access changes. ``access`` and
    /// ``settingsChangeMissedRuta`` keep their last values.
    public func stop() {
        updates.forEach { $0.cancel() }
        updates = []
    }

    // MARK: Updates

    /// Takes a new access level. Any change of level means System Settings
    /// did reach Ruta, so an earlier "missed" no longer holds.
    private func update(_ newAccess: AccessibilityAccess) {
        if newAccess != access {
            settingsChangeMissedRuta = false
        }
        access = newAccess
    }

    /// Records a settings change that left Ruta at `reportedAccess`.
    private func noteMissedChange(leaving reportedAccess: AccessibilityAccess) {
        if Self.isMiss(reporting: reportedAccess, whileAccessIs: access) {
            settingsChangeMissedRuta = true
        }
    }

    /// Whether a report that a settings change left Ruta at `reportedAccess`
    /// means the user's change missed Ruta, given Ruta's current `access`.
    ///
    /// Only with no access at all. With some, adding apps to Ruta's own list
    /// leaves its level unchanged too, and isn't a miss. And the report must
    /// agree with `access`: the two streams are separate, so it can arrive
    /// after a later change of level has already been taken.
    static func isMiss(
        reporting reportedAccess: AccessibilityAccess, whileAccessIs access: AccessibilityAccess
    )
        -> Bool
    {
        reportedAccess == .none && access == .none
    }

    /// Asks the system to prompt the user, where it allows that (see
    /// ``AccessibilityAuthorizing/requestAccess()``). The change, if the user
    /// makes it, arrives through ``access``.
    public func requestAccess() {
        permissions.requestAccess()
    }
}
