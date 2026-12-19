import AppKit
import Foundation
import RutaCore
import os

private let logger = Logger.ruta(.events)

/// Ruta's ``AccessibilityAuthorizing``: whether Ruta may use Accessibility, and
/// a stream of changes to that.
///
/// ## How a change is noticed, without polling
/// macOS has no callback that says "your Accessibility permission changed".
/// Two events hint that it may have:
/// - `com.apple.accessibility.api`, a distributed notification posted whenever
///   the Accessibility list in System Settings changes, for any app.
/// - Ruta becoming the active app. After flipping the switch, the user usually
///   comes back to Ruta.
///
/// On each hint the monitor reads `AXIsProcessTrusted()` again, and tells
/// listeners only if the value changed (``TrustChangeFilter``).
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when done; both are
/// idempotent, and the monitor can be started again. Without `start()`,
/// ``trustChanges()`` still yields the current value but never a change.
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

    /// How long after `com.apple.accessibility.api` to check trust one more time.
    /// See ``scheduleSettledRecheck()``.
    static let defaultSettleDelay: Duration = .milliseconds(500)

    private nonisolated let trustAPI: AccessibilityTrustAPI
    /// Carries each change to every ``trustChanges()`` stream.
    private nonisolated let changes = AsyncBroadcaster<Bool>()
    private let distributedCenter: NotificationCenter
    private let applicationCenter: NotificationCenter
    private let settleDelay: Duration

    /// What listeners were last told, so a re-check only broadcasts real changes.
    private var filter = TrustChangeFilter()
    /// The two notification registrations while started; empty while stopped.
    private var observations: [NotificationObservation] = []
    /// The pending one-shot re-check after `com.apple.accessibility.api`, if any.
    private var settledRecheck: Task<Void, Never>?

    /// A monitor of Ruta's real Accessibility permission.
    public convenience init() {
        self.init(
            trustAPI: .system,
            distributedCenter: DistributedNotificationCenter.default(),
            applicationCenter: .default,
            settleDelay: Self.defaultSettleDelay
        )
    }

    /// The designated initializer, which lets tests substitute every dependency.
    ///
    /// - Parameters:
    ///   - trustAPI: Checks the permission and shows the prompt.
    ///   - distributedCenter: Where `com.apple.accessibility.api` is posted.
    ///   - applicationCenter: Where `NSApplication.didBecomeActiveNotification` is posted.
    ///   - settleDelay: How long after `com.apple.accessibility.api` to check once more.
    init(
        trustAPI: AccessibilityTrustAPI,
        distributedCenter: NotificationCenter,
        applicationCenter: NotificationCenter,
        settleDelay: Duration
    ) {
        self.trustAPI = trustAPI
        self.distributedCenter = distributedCenter
        self.applicationCenter = applicationCenter
        self.settleDelay = settleDelay
    }

    isolated deinit {
        stop()
        changes.finish()
    }

    // MARK: AccessibilityAuthorizing

    /// Whether Ruta has the permission right now. Read fresh on every access,
    /// because the user can revoke it at any moment.
    public nonisolated var isTrusted: Bool {
        trustAPI.isTrusted()
    }

    /// A new stream that yields the current value first, then each change.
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
    public nonisolated func trustChanges() -> AsyncStream<Bool> {
        let broadcasts = changes.stream()
        let current = trustAPI.isTrusted()
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self)
        continuation.yield(current)
        let forwarder = Task {
            var filter = TrustChangeFilter(lastReported: current)
            for await trusted in broadcasts where filter.shouldReport(trusted) {
                continuation.yield(trusted)
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in forwarder.cancel() }
        return stream
    }

    /// Shows the system prompt that sends the user to System Settings to grant
    /// the permission. The change, if the user makes it, arrives through
    /// ``trustChanges()``.
    public nonisolated func requestTrust() {
        logger.info("Asking the user for Accessibility permission")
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
                self?.accessibilityListChanged()
            },
            NotificationObservation(NSApplication.didBecomeActiveNotification, on: applicationCenter) { [weak self] in
                self?.recheck()
            },
        ]
        recheck()
    }

    /// Stops listening and cancels a pending re-check. Existing streams stay
    /// open; they hear about changes again after the next ``start()``.
    public func stop() {
        guard !observations.isEmpty else { return }
        logger.info("Stopped watching Accessibility permission")
        observations = []
        settledRecheck?.cancel()
        settledRecheck = nil
    }

    // MARK: Re-checking

    /// Reads the permission and broadcasts it if it changed.
    private func recheck() {
        let trusted = trustAPI.isTrusted()
        guard filter.shouldReport(trusted) else { return }
        logger.notice("Accessibility permission is \(trusted ? "granted" : "not granted", privacy: .public)")
        changes.yield(trusted)
    }

    /// The Accessibility list changed in System Settings, perhaps for Ruta.
    private func accessibilityListChanged() {
        recheck()
        scheduleSettledRecheck()
    }

    /// Checks one more time, ``settleDelay`` after `com.apple.accessibility.api`.
    ///
    /// **Why this is not polling.** The notification is posted a moment *before*
    /// `AXIsProcessTrusted()` returns the new value, so the immediate check in
    /// ``accessibilityListChanged()`` can still see the old one. This re-check
    /// is a single, one-shot follow-up to one notification. It never reschedules
    /// itself: if it still finds no change, nothing runs until the next
    /// notification or app activation. A newer notification replaces a pending
    /// re-check instead of adding a second one, and ``stop()`` cancels it.
    private func scheduleSettledRecheck() {
        settledRecheck?.cancel()
        settledRecheck = Task { [weak self, settleDelay] in
            do {
                try await Task.sleep(for: settleDelay)
            } catch {
                return  // Cancelled by stop() or replaced by a newer notification.
            }
            self?.recheck()
        }
    }
}
