import AppKit
import Foundation
import RutaCore
import os

private let logger = Logger.ruta(.events)

/// Ruta's ``AccessibilityAuthorizing``: how much Accessibility access Ruta
/// has (none, some apps, or every app), and a stream of changes to that.
///
/// ## How a change is noticed, without polling
/// macOS has no callback that says "your Accessibility permission changed".
/// Three events hint that it may have:
/// - `com.apple.accessibility.api`, a distributed notification posted whenever
///   the Accessibility list in System Settings changes, for any app. It can
///   arrive a moment *before* the system reports the new value, so the check
///   it triggers may still see the old one.
/// - Ruta becoming the active app (`NSApplication.didBecomeActiveNotification`).
/// - Any app becoming active (`NSWorkspace.didActivateApplicationNotification`).
///   After flipping the switch, the user leaves System Settings for some app,
///   Ruta or another, and by then the new value is visible. This is what
///   catches a change the notification arrived too early for.
///
/// On each hint the monitor checks the access level again, right away, and
/// tells listeners only if it changed (``AccessChangeFilter``). Nothing is
/// scheduled for later: a check that finds no change simply waits for the
/// next hint.
///
/// ## A change that missed Ruta
/// When the Accessibility list changed but Ruta's level didn't, the user
/// most likely allowed a different app: Ruta instead of Ruta Dev, say, which
/// macOS treats as separate apps. The monitor reports that on its own stream,
/// ``settingsChangesThatMissedRuta()``. Deciding it here, with the same
/// filter that decides what's a change, keeps the two streams consistent: a
/// check is one or the other, never both.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when done; both are
/// idempotent, and the monitor can be started again. Without `start()`,
/// ``accessChanges()`` still yields the current level but never a change.
///
/// ## Threading
/// The monitor's state lives on the main actor, where the notifications arrive.
/// The ``AccessibilityAuthorizing`` members are `nonisolated`, so they can be
/// called from anywhere: they only touch the system call and the broadcaster,
/// both of which are thread-safe.
@MainActor
public final class AccessibilityPermissionMonitor: AccessibilityAuthorizing {
    /// The distributed notification macOS posts when the Accessibility list changes.
    static let accessibilityListChanged = Notification.Name("com.apple.accessibility.api")

    private nonisolated let trustAPI: AccessibilityTrustAPI
    /// Carries each change to every ``accessChanges()`` stream.
    private nonisolated let changes = AsyncBroadcaster<AccessibilityAccess>()
    /// Carries each settings change that left Ruta's level as it was to every
    /// ``settingsChangesThatMissedRuta()`` stream.
    private nonisolated let missedChanges = AsyncBroadcaster<AccessibilityAccess>()
    private let distributedCenter: NotificationCenter
    private let applicationCenter: NotificationCenter
    private let workspaceCenter: NotificationCenter

    /// What listeners were last told, so a re-check only broadcasts real changes.
    private var filter = AccessChangeFilter()
    /// The notification registrations while started; empty while stopped.
    private var observations: [NotificationObservation] = []

    /// A monitor of Ruta's real Accessibility permission.
    public convenience init() {
        self.init(
            trustAPI: .system,
            distributedCenter: DistributedNotificationCenter.default(),
            applicationCenter: .default,
            workspaceCenter: NSWorkspace.shared.notificationCenter
        )
    }

    /// The designated initializer, which lets tests substitute every dependency.
    ///
    /// - Parameters:
    ///   - trustAPI: Checks the access level and shows the prompt.
    ///   - distributedCenter: Where `com.apple.accessibility.api` is posted.
    ///   - applicationCenter: Where `NSApplication.didBecomeActiveNotification` is posted.
    ///   - workspaceCenter: Where `NSWorkspace.didActivateApplicationNotification` is posted.
    init(
        trustAPI: AccessibilityTrustAPI,
        distributedCenter: NotificationCenter,
        applicationCenter: NotificationCenter,
        workspaceCenter: NotificationCenter
    ) {
        self.trustAPI = trustAPI
        self.distributedCenter = distributedCenter
        self.applicationCenter = applicationCenter
        self.workspaceCenter = workspaceCenter
    }

    isolated deinit {
        stop()
        changes.finish()
        missedChanges.finish()
    }

    // MARK: AccessibilityAuthorizing

    /// How much access Ruta has right now. Read fresh on every access, because
    /// the user can change it at any moment.
    public nonisolated var access: AccessibilityAccess {
        trustAPI.access()
    }

    /// A new stream that yields the current level first, then each change.
    ///
    /// Two details keep each stream exact:
    /// - It subscribes to the broadcaster *before* reading the current value,
    ///   so a change that lands in between isn't lost.
    /// - That order can make the first broadcast repeat the current value, and
    ///   ``start()`` deliberately broadcasts once to catch up earlier listeners.
    ///   So each stream filters out values equal to the one it last yielded.
    ///
    /// The filtering happens in a small forwarding task, which ends when the
    /// stream's consumer stops listening.
    public nonisolated func accessChanges() -> AsyncStream<AccessibilityAccess> {
        let broadcasts = changes.stream()
        let current = trustAPI.access()
        let (stream, continuation) = AsyncStream.makeStream(of: AccessibilityAccess.self)
        continuation.yield(current)
        let forwarder = Task {
            var filter = AccessChangeFilter(lastReported: current)
            for await access in broadcasts where filter.shouldReport(access) {
                continuation.yield(access)
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in forwarder.cancel() }
        return stream
    }

    /// A new stream of settings changes that left Ruta's level as it was.
    /// Unlike ``accessChanges()`` it has no current value to start with:
    /// there's nothing to report until the user changes something.
    public nonisolated func settingsChangesThatMissedRuta() -> AsyncStream<AccessibilityAccess> {
        missedChanges.stream()
    }

    /// Asks the system to prompt the user, where it allows that (before
    /// macOS 27.3; see ``AccessibilityAuthorizing/requestAccess()``). The
    /// change, if the user makes it, arrives through ``accessChanges()``.
    public nonisolated func requestAccess() {
        logger.info("Requesting Accessibility permission")
        trustAPI.prompt()
    }

    // MARK: Lifecycle

    /// Starts listening for the hints that the permission changed, and checks
    /// once right away.
    ///
    /// That first check broadcasts the current value to streams created before
    /// `start()`, so a listener that subscribed early catches up with any change
    /// it missed. Streams drop it if they already have that value.
    public func start() {
        guard observations.isEmpty else { return }
        logger.info("Watching Accessibility permission")
        observations = [
            NotificationObservation(Self.accessibilityListChanged, on: distributedCenter) { [weak self] in
                self?.recheck(afterSettingsChange: true)
            },
            NotificationObservation(NSApplication.didBecomeActiveNotification, on: applicationCenter) {
                [weak self] in self?.recheck()
            },
            NotificationObservation(NSWorkspace.didActivateApplicationNotification, on: workspaceCenter) {
                [weak self] in self?.recheck()
            },
        ]
        recheck()
    }

    /// Stops listening. Existing streams stay open; they hear about changes
    /// again after the next ``start()``.
    public func stop() {
        guard !observations.isEmpty else { return }
        logger.info("Stopped watching Accessibility permission")
        observations = []
    }

    // MARK: Re-checking

    /// Reads the access level and broadcasts it if it changed.
    ///
    /// - Parameter afterSettingsChange: Whether the hint was the Accessibility
    ///   list changing. If so and Ruta's level didn't, the change missed Ruta,
    ///   and ``settingsChangesThatMissedRuta()`` hears about it instead.
    private func recheck(afterSettingsChange: Bool = false) {
        let access = trustAPI.access()
        if filter.shouldReport(access) {
            logger.notice("Accessibility access is now \(access, privacy: .public)")
            changes.yield(access)
        } else if afterSettingsChange {
            logger.notice(
                "Accessibility settings changed, but Ruta's access is still \(access, privacy: .public)")
            missedChanges.yield(access)
        }
    }
}
