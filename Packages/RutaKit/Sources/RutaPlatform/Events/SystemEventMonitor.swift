import AppKit
import Foundation
import RutaCore
import os

private let logger = Logger.ruta(.events)

/// Ruta's ``SystemEventSource``: turns AppKit notifications and per-app
/// `AXObserver` callbacks into one stream of ``SystemEvent``s.
///
/// ## Where events come from
/// | Source | Thread | Events |
/// |---|---|---|
/// | `NSWorkspace.shared.notificationCenter` | main | `.application*`, `.activeSpaceChanged` |
/// | `NotificationCenter.default` | main | `.displaysChanged` |
/// | One `AXObserver` per regular app (``ApplicationObserver``) | AX thread | `.window*`, `.focusedWindowChanged` |
///
/// All three feed one `AsyncBroadcaster`. Its lock makes each `yield` reach
/// every listener before the next one starts, so all listeners see events in
/// the same order. Events from the same source arrive in the order they
/// happened; between the main thread and the AX thread there is no defined
/// order.
///
/// ## When an app quits
/// Every window Ruta was tracking for the app is reported with
/// `.windowDestroyed`, so a listener that forgets windows on destroy (marked
/// windows) never keeps one from an app that's gone. The app may announce
/// some of those closings itself while quitting; those arrive before or after
/// its `.applicationTerminated`. The rest are reported when its observer
/// detaches, after `.applicationTerminated`. Each window is reported once.
/// Windows are *not* reported destroyed when observing stops for another
/// reason (``stop()``, or Accessibility access revoked): they still exist.
///
/// ## Lifecycle
/// ``start()`` registers the notifications and subscribes to
/// ``AccessibilityAuthorizing/accessChanges()``. AX observers attach only
/// while Accessibility access is granted, for some apps or all, and follow
/// the rules in ``ObserverAttachmentPolicy``. ``stop()`` undoes all of it.
/// Both are idempotent, and the monitor can be started again after stopping.
/// Streams from ``events()`` stay open across stop and start; they end when
/// the monitor is deallocated.
///
/// ## Threading
/// The monitor lives on the main actor: AppKit notifications arrive there, and
/// the app starts and stops it from there. Observer work belongs to `AXActor`,
/// so the monitor hands each attach or detach over as `Task { @AXActor in ... }`.
/// Such a task is enqueued on the actor when it's created, and the AX thread
/// runs its queue in order, so requests are applied in the order they were
/// made. (Even if a detach for a quit app overtook its attach, attaching to a
/// process that no longer exists fails and leaves nothing behind.)
///
/// Notifications use the classic `NotificationCenter` API rather than the
/// typed messages of macOS 26, because `NSApplication`'s notifications only
/// gain typed messages in macOS 27. One mechanism for all of them is simpler.
@MainActor
public final class SystemEventMonitor: SystemEventSource {
    private nonisolated let broadcaster: AsyncBroadcaster<SystemEvent>
    private let permissions: any AccessibilityAuthorizing
    private let observers: any ObserverAttaching
    private let workspaceCenter: NotificationCenter
    private let applicationCenter: NotificationCenter
    private let runningApplications: @MainActor () -> [WorkspaceApplication]

    private var policy: ObserverAttachmentPolicy
    /// The notification registrations while running; empty while stopped.
    private var observations: [NotificationObservation] = []
    /// Consumes `permissions.accessChanges()` while running; nil while stopped.
    private var accessUpdates: Task<Void, Never>?

    /// A monitor of the real system.
    ///
    /// - Parameter permissions: Tells the monitor when Accessibility access
    ///   changes, so it can attach or detach its observers. Start it too.
    public convenience init(permissions: any AccessibilityAuthorizing) {
        self.init(
            permissions: permissions,
            workspaceCenter: NSWorkspace.shared.notificationCenter,
            applicationCenter: .default,
            runningApplications: { WorkspaceApplication.allRunning(in: .shared) },
            makeObservers: { publish in ApplicationObserverPool(publish: publish) }
        )
    }

    /// The designated initializer, which lets tests replace every source of
    /// events and record what the monitor attaches instead of attaching
    /// real `AXObserver`s.
    ///
    /// - Parameters:
    ///   - permissions: Reports Accessibility access and its changes.
    ///   - workspaceCenter: Where `NSWorkspace` posts app and Space notifications.
    ///   - applicationCenter: Where `NSApplication` posts display changes.
    ///   - runningApplications: Lists the running apps. Called when access
    ///     is granted, to observe every eligible app that's already running.
    ///   - makeObservers: Creates what attaches and detaches the per-app
    ///     observers, given the function their events are published through.
    init(
        permissions: any AccessibilityAuthorizing,
        workspaceCenter: NotificationCenter,
        applicationCenter: NotificationCenter,
        runningApplications: @escaping @MainActor () -> [WorkspaceApplication],
        makeObservers: (_ publish: @escaping @Sendable (SystemEvent) -> Void) -> any ObserverAttaching
    ) {
        let broadcaster = AsyncBroadcaster<SystemEvent>()
        self.broadcaster = broadcaster
        self.permissions = permissions
        self.workspaceCenter = workspaceCenter
        self.applicationCenter = applicationCenter
        self.runningApplications = runningApplications
        observers = makeObservers { broadcaster.yield($0) }
        policy = ObserverAttachmentPolicy(ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    /// Stops the monitor if it's still running (so its observers detach and
    /// its tasks end), then ends every stream. `isolated` so it can reach the
    /// monitor's main-actor state.
    isolated deinit {
        stop()
        broadcaster.finish()
    }

    // MARK: SystemEventSource

    /// A new, independent stream of every event from now on.
    public nonisolated func events() -> AsyncStream<SystemEvent> {
        broadcaster.stream()
    }

    // MARK: Lifecycle

    /// Starts watching. Does nothing if already started.
    public func start() {
        guard !isRunning else { return }
        logger.info("Starting system event monitor")
        observations = SystemNotification.allCases.map { notification in
            NotificationObservation(
                notification.name,
                on: center(for: notification),
                // NSRunningApplication is Sendable, so it can cross to the
                // main-actor handler, which copies its facts there.
                extract: { posted in
                    posted.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                },
                handler: { [weak self] running in
                    self?.receive(notification, application: running.map(WorkspaceApplication.init))
                }
            )
        }
        let accessChanges = permissions.accessChanges()
        // Created on the main actor, so the loop body runs there too.
        accessUpdates = Task { [weak self] in
            for await access in accessChanges {
                // stop() cancels this task. A value that was already buffered
                // must not reach a stopped monitor, or one started again.
                guard !Task.isCancelled else { return }
                self?.accessChanged(to: access)
            }
        }
    }

    /// Stops watching and detaches every observer. Does nothing if not running.
    public func stop() {
        guard let accessUpdates else { return }
        logger.info("Stopping system event monitor")
        accessUpdates.cancel()
        self.accessUpdates = nil
        observations = []
        // Forget the access level too, so the next start() attaches from scratch.
        policy = ObserverAttachmentPolicy(ownPID: policy.ownPID)
        perform(.detachAll)
    }

    private var isRunning: Bool {
        accessUpdates != nil
    }

    // MARK: Reacting

    /// Publishes the event a notification means, then adjusts the observers.
    private func receive(_ notification: SystemNotification, application: WorkspaceApplication?) {
        if let event = notification.event(for: application, ownPID: policy.ownPID) {
            broadcaster.yield(event)
        }
        if let action = policy.action(for: notification, application: application) {
            perform(action)
        }
    }

    private func accessChanged(to access: AccessibilityAccess) {
        // An autoclosure: the running apps are only listed if access is granted.
        let action = policy.accessChanged(
            to: access,
            runningApplications: runningApplications()
        )
        if let action {
            perform(action)
        }
    }

    /// Hands an attach or detach to the observers on the AX thread.
    private func perform(_ action: ObserverAttachmentPolicy.Action) {
        let observers = self.observers
        Task { @AXActor in observers.apply(action) }
    }

    private func center(for notification: SystemNotification) -> NotificationCenter {
        switch notification.center {
        case .workspace: workspaceCenter
        case .application: applicationCenter
        }
    }
}
