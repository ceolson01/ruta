import Foundation

/// One `NotificationCenter` registration whose handler runs on the main actor.
/// The registration lasts exactly as long as this object.
///
/// A registration has to be undone on the same center it was made on, with the
/// token or observer it was made with. Tying that to this object's lifetime (the
/// way `AnyCancellable` works in Combine) means an owner stops observing simply
/// by dropping its observations, and can't remove one from the wrong center.
///
/// ## Main thread
/// The handler always runs on the main thread, which is what makes the
/// `MainActor.assumeIsolated` calls below safe:
/// - Ordinary centers deliver to a block registered with `queue: .main`. When
///   the poster is already on the main thread, the block runs before `post`
///   returns.
/// - A `DistributedNotificationCenter` (notifications from other processes)
///   always delivers on the main thread, as its documentation states. It also
///   needs special handling: AppKit *suspends* distributed delivery while an app
///   is inactive and only hands the held notifications over when it becomes
///   active again. Ruta is a menu bar app that is almost never active, so it
///   registers with `.deliverImmediately`. Only the selector-based API takes a
///   suspension behavior, hence ``DistributedNotificationReceiver``.
///
/// ## Payloads
/// `Notification` isn't `Sendable` (its `userInfo` can hold anything), so it
/// can't be handed to main-actor code. Instead, an `extract` closure pulls the
/// `Sendable` facts the handler needs out of it, on the delivering thread, and
/// only those cross over.
final class NotificationObservation {
    private let removeRegistration: () -> Void

    /// Starts observing `name` on `center`, from any sender, passing the handler
    /// what `extract` pulls out of each notification.
    init<Payload: Sendable>(
        _ name: Notification.Name,
        on center: NotificationCenter,
        extract: @escaping @Sendable (Notification) -> Payload,
        handler: @escaping @MainActor @Sendable (Payload) -> Void
    ) {
        if let distributed = center as? DistributedNotificationCenter {
            // The center doesn't retain the receiver; the closure below does.
            let receiver = DistributedNotificationReceiver { notification in
                let payload = extract(notification)
                MainActor.assumeIsolated { handler(payload) }
            }
            distributed.addObserver(
                receiver,
                selector: #selector(DistributedNotificationReceiver.receive(_:)),
                name: name,
                object: nil,
                suspensionBehavior: .deliverImmediately
            )
            removeRegistration = { distributed.removeObserver(receiver, name: name, object: nil) }
        } else {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { notification in
                let payload = extract(notification)
                MainActor.assumeIsolated { handler(payload) }
            }
            removeRegistration = { center.removeObserver(token) }
        }
    }

    /// Starts observing `name` on `center`, from any sender, for a handler that
    /// only needs to know the notification was posted.
    convenience init(
        _ name: Notification.Name,
        on center: NotificationCenter,
        handler: @escaping @MainActor @Sendable () -> Void
    ) {
        self.init(name, on: center, extract: { _ in () }, handler: { _ in handler() })
    }

    deinit {
        removeRegistration()
    }
}

/// The target object the selector-based distributed notification API calls.
///
/// Distributed notifications are always delivered on the main thread, so
/// `receive` is too.
private final class DistributedNotificationReceiver: NSObject {
    private let deliver: @Sendable (Notification) -> Void

    init(deliver: @escaping @Sendable (Notification) -> Void) {
        self.deliver = deliver
    }

    @objc func receive(_ notification: Notification) {
        deliver(notification)
    }
}
