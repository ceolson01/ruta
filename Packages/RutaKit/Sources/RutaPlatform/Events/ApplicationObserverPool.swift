import RutaCore
import os

private let logger = Logger.ruta(.events)

/// The set of ``ApplicationObserver``s, at most one per app.
///
/// The pool owns every observer between its `attach` and its `detach`, which is
/// what keeps the two balanced (see "Lifetime of the refcon" on
/// ``ApplicationObserver``). Every method is idempotent, so callers can ask for
/// the state they want without tracking what's already attached.
@AXActor
final class ApplicationObserverPool {
    private var observers: [ProcessID: ApplicationObserver] = [:]
    private let publish: @Sendable (SystemEvent) -> Void

    /// - Parameter publish: Receives every event from every observer, on the
    ///   AX thread.
    nonisolated init(publish: @escaping @Sendable (SystemEvent) -> Void) {
        self.publish = publish
    }

    /// Starts observing each app that isn't observed yet.
    ///
    /// An app that can't be observed right now is skipped and logged. Nothing
    /// is retried here: the next event that asks for it (the app activating,
    /// or permission being granted again) tries again.
    func attach(_ applications: [RunningApplication]) {
        for application in applications where observers[application.pid] == nil {
            do {
                observers[application.pid] = try ApplicationObserver.attach(to: application, publish: publish)
            } catch {
                let reason = String(describing: error)
                logger.info("Can't observe \(application.name, privacy: .public) yet: \(reason, privacy: .public)")
            }
        }
    }

    /// Stops observing one app, if it's observed.
    func detach(_ pid: ProcessID, reason: ApplicationObserver.DetachReason) {
        observers.removeValue(forKey: pid)?.detach(reason)
    }

    /// Stops observing every app, while they keep running.
    func detachAll() {
        let detaching = observers.values
        observers.removeAll()
        for observer in detaching {
            observer.detach(.observationEnded)
        }
    }
}
