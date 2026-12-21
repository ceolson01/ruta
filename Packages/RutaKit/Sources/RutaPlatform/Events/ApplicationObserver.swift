import ApplicationServices
import CoreFoundation
import RutaCore
import os

private let logger = Logger.ruta(.events)
private let signposter = OSSignposter.ruta(.events)

/// Watches one app's windows through an `AXObserver` and publishes what happens
/// to them as ``SystemEvent``s.
///
/// ## How an AXObserver works
/// 1. `AXObserverCreate` makes an observer for one process and gives it a C
///    callback function.
/// 2. `AXObserverAddNotification` asks the app to report one notification about
///    one element (the app itself, or a window). Each registration carries a
///    `refcon`: an untyped pointer that is handed back to the callback.
/// 3. The app sends each notification as a Mach message to the observer's
///    *run loop source*. A source does nothing until it's added to a thread's
///    run loop; from then on, that thread's run loop calls the callback whenever
///    a message arrives.
///
/// Ruta adds every observer's source to the AX thread's run loop
/// (``AXActor/addRunLoopSource(_:)``). So every callback runs on that thread,
/// one at a time, between the other Accessibility calls Ruta makes there, and
/// reaches this class's `AXActor`-isolated state with
/// ``AXActor/assumeIsolated(_:file:line:)``.
///
/// ## Lifetime of the refcon
/// The callback is a C function, so it can't capture anything. It finds this
/// object through `refcon`, an `Unmanaged` pointer to `self`. A raw pointer
/// doesn't keep its object alive, so the lifetime is managed by hand:
/// - ``attach(to:publish:)`` takes an explicit +1 retain on `self` for the
///   pointer (`Unmanaged.passRetained`). While the source can deliver callbacks,
///   the object can't be freed, whatever its owner does.
/// - ``detach(_:)`` first removes the run loop source, then gives the retain
///   back (`release()`). Both run on the AX thread, the only thread that services
///   the source, so once it's removed no callback is running or can start, and
///   the release is safe.
///
/// So every successful `attach` must be balanced by exactly one `detach`, or
/// the observer leaks. ``ApplicationObserverPool`` guarantees that.
///
/// ## Hung apps
/// Registering a notification is a call to the app, like any other
/// Accessibility call, so a hung app could stall the AX thread. Every call
/// gives up after the process-wide messaging timeout
/// (``AXElement/messagingTimeout``), which ``AXActor`` sets when its thread starts.
/// The observer doesn't set a timeout of its own: one set on the app element
/// would cover only that element object, not the per-window registrations.
@AXActor
final class ApplicationObserver {
    /// Why an observer is detaching, which decides how much cleanup it does.
    /// The raw value is how the reason reads in the log.
    enum DetachReason: String, Hashable, Sendable {
        /// The app quit. Its registrations died with the process, so there's
        /// nothing to unregister. Its windows closed with it, but no
        /// destroyed notification will come for them, so the observer reports
        /// each tracked window as destroyed itself.
        case applicationTerminated = "the app quit"
        /// Ruta stopped observing (the monitor stopped, or Accessibility
        /// access was revoked). The app is still running, so every
        /// registration is removed from it. Its windows still exist, so
        /// nothing is reported.
        case observationEnded = "observation ended"
    }

    let application: RunningApplication
    private let applicationElement: AXElement
    private let observer: AXObserver
    private let publish: @Sendable (SystemEvent) -> Void
    private var windows: WindowTracker<AXElement>
    /// The +1 retain backing every `refcon`. Non-nil exactly while attached.
    private var callbackContext: Unmanaged<ApplicationObserver>?

    private init(
        application: RunningApplication,
        applicationElement: AXElement,
        observer: AXObserver,
        publish: @escaping @Sendable (SystemEvent) -> Void
    ) {
        self.application = application
        self.applicationElement = applicationElement
        self.observer = observer
        self.publish = publish
        windows = WindowTracker(pid: application.pid)
    }

    /// Creates an observer for `application` and starts receiving its
    /// notifications.
    ///
    /// Attaching registers the app-level notifications, then finds the app's
    /// existing windows and registers the per-window notifications on each.
    /// Windows that already exist are tracked silently; only windows created
    /// later are published as ``SystemEvent/windowCreated(_:_:)``.
    ///
    /// - Parameter publish: Called on the AX thread with every event.
    /// - Throws: Why the app can't be observed. Nothing is left behind: the
    ///   caller can simply try again later.
    static func attach(
        to application: RunningApplication,
        publish: @escaping @Sendable (SystemEvent) -> Void
    ) throws(AXFailure) -> ApplicationObserver {
        var created: AXObserver?
        let error = AXObserverCreate(application.pid, observerCallback, &created)
        guard error == .success else { throw AXFailure(error) }
        guard let created else { throw .other(code: error.rawValue) }

        let applicationElement = AXElement.application(pid: application.pid)

        let observer = ApplicationObserver(
            application: application,
            applicationElement: applicationElement,
            observer: created,
            publish: publish
        )
        try observer.start()
        return observer
    }

    /// Stops receiving notifications and releases the callback context. Safe to
    /// call more than once.
    func detach(_ reason: DetachReason) {
        guard let callbackContext else { return }
        // From here on, no callback can run: this is the only thread that
        // services the source.
        AXActor.removeRunLoopSource(AXObserverGetRunLoopSource(observer))

        let trackedWindows = windows.untrackAll()
        switch reason {
        case .applicationTerminated:
            // Listeners such as marked windows forget a window only when it's
            // destroyed. A quitting app sends that for some windows, or none,
            // so report every window still tracked.
            for windowID in trackedWindows.values {
                publish(.windowDestroyed(windowID))
            }
        case .observationEnded:
            // Best effort: a failure means the element is already gone, or
            // access was revoked, and either way the registration is dead.
            for notification in AXNotification.applicationLevel {
                unregister(notification, from: applicationElement)
            }
            for window in trackedWindows.keys {
                for notification in AXNotification.windowLevel {
                    unregister(notification, from: window)
                }
            }
        }

        self.callbackContext = nil
        callbackContext.release()  // Balances the passRetained in start().
        logger.debug(
            "Stopped observing \(self.application.name, privacy: .public): \(reason.rawValue, privacy: .public)")
    }

    /// Handles one notification. Called by ``observerCallback`` on the AX thread.
    ///
    /// Each one is a signpost interval (`events` category), named for the
    /// app and the notification. Apps send these whenever their windows
    /// change, including while Ruta sits idle, so a recording that shows
    /// Ruta busy at rest shows here which app keeps waking it.
    fileprivate func receive(_ name: String, from element: AXElement) {
        signposter.withInterval("AX notification", "\(self.application.name): \(name)") {
            handle(name, from: element)
        } summary: {
            $0 ? "reported" : "nothing to report"
        }
    }

    /// Handles one notification, and returns whether it reported an event.
    private func handle(_ name: String, from element: AXElement) -> Bool {
        guard let notification = AXNotification(name: name) else {
            logger.debug("Ignoring unexpected Accessibility notification \(name, privacy: .public)")
            return false
        }
        let outcome = windows.handle(notification, from: element) { try? element.windowID() }
        if let event = outcome.event {
            publish(event)
        }
        if let newWindow = outcome.newWindow {
            observe(newWindow)
        }
        return outcome.event != nil
    }

    // MARK: Attaching

    /// Takes the callback context, schedules the source, and registers
    /// everything. Undoes all of it if the app-level registrations fail.
    private func start() throws(AXFailure) {
        callbackContext = Unmanaged.passRetained(self)
        AXActor.addRunLoopSource(AXObserverGetRunLoopSource(observer))

        // Without both app-level notifications the observer would silently
        // miss new windows or focus changes, so it's all or nothing. A common
        // cause is an app that has launched but can't answer Accessibility yet;
        // its next activation tries again (see ObserverAttachmentPolicy).
        for notification in AXNotification.applicationLevel {
            do {
                try register(notification, on: applicationElement)
            } catch {
                detach(.observationEnded)
                throw error
            }
        }

        trackExistingWindows()
        logger.info(
            """
            Observing \(self.application.name, privacy: .public) (pid \(self.application.pid)), \
            \(self.windows.trackedWindows.count) windows
            """
        )
    }

    /// Tracks and observes the windows the app already has.
    private func trackExistingWindows() {
        let existing: [AXElement]
        do {
            existing = try applicationElement.value(of: .windows) ?? []
        } catch {
            logger.debug(
                "Couldn't list \(self.application.name, privacy: .public)'s windows: \(error, privacy: .public)")
            return
        }
        for window in existing {
            // A window without an ID (some apps expose odd placeholder windows)
            // can't be identified in events, so it isn't tracked.
            guard let id = try? window.windowID(), windows.track(window, as: id) else { continue }
            observe(window)
        }
    }

    /// Registers the per-window notifications on a window the tracker just
    /// started tracking.
    private func observe(_ window: AXElement) {
        for notification in AXNotification.windowLevel {
            do {
                try register(notification, on: window)
            } catch .elementGone {
                // The window closed before Ruta could watch it, so its destroyed
                // notification will never come. Report it gone now instead.
                if let id = windows.untrack(window) {
                    publish(.windowDestroyed(id))
                }
                return
            } catch {
                logger.debug("Couldn't register \(notification.name, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    // MARK: Registrations

    /// Asks the app to send `notification` about `element` to this observer.
    private func register(_ notification: AXNotification, on element: AXElement) throws(AXFailure) {
        guard let callbackContext else {
            // Registrations only happen while attached, so this is a bug.
            assertionFailure("Registering a notification on a detached observer")
            return
        }
        let error = AXObserverAddNotification(
            observer,
            element.raw,
            notification.name as CFString,
            callbackContext.toOpaque()
        )
        guard error == .success else { throw AXFailure(error) }
    }

    /// Withdraws a registration, ignoring failures (see ``detach(_:)``).
    private func unregister(_ notification: AXNotification, from element: AXElement) {
        _ = AXObserverRemoveNotification(observer, element.raw, notification.name as CFString)
    }
}

/// The C function every Ruta `AXObserver` calls.
///
/// The AX thread's run loop calls it directly, outside any Swift task, which is
/// why it asserts its isolation with `AXActor.assumeIsolated` instead of
/// awaiting. `refcon` is the pointer registered with each notification: an
/// *unretained* reference here, because the observer holds its own +1 for as
/// long as callbacks can arrive (see "Lifetime of the refcon" above).
private func observerCallback(
    _: AXObserver,
    _ element: AXUIElement,
    _ notification: CFString,
    _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    let observer = Unmanaged<ApplicationObserver>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    let element = AXElement(element)
    AXActor.assumeIsolated {
        observer.receive(name, from: element)
    }
}
