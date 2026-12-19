import RutaCore

/// The bookkeeping behind one app's `AXObserver`: which window element has
/// which ``WindowID``, and what each Accessibility notification means.
///
/// ## Why a registry
/// A window's ID is read from its element (`AXElement.windowID()`), which only
/// works while the window exists. By the time `kAXUIElementDestroyedNotification`
/// arrives, the window is gone and the element can't be asked anything. So the
/// tracker remembers each window's ID while it's alive and looks it up by
/// element when it closes. The lookup works because `AXElement` compares and
/// hashes through `CFEqual` and `CFHash`: the element a callback receives equals
/// the one registered earlier, even though it's a different object.
///
/// ## Why generic
/// This is pure bookkeeping. It's generic over the element type and takes the
/// ID lookup as a closure, so tests drive it with plain values and never touch
/// Accessibility. ``ApplicationObserver`` uses it with `AXElement`.
struct WindowTracker<Element: Hashable> {
    /// What one notification means for the app's windows.
    struct Outcome: Hashable {
        /// The event to publish, if any.
        var event: SystemEvent?
        /// A window the tracker started tracking just now. The observer must
        /// register the per-window notifications (``AXNotification/windowLevel``)
        /// on it.
        var newWindow: Element?

        /// Nothing to publish or register.
        static var ignored: Outcome { Outcome(event: nil, newWindow: nil) }
    }

    /// The process whose windows these are, for the events that carry it.
    let pid: ProcessID
    private var windowIDs: [Element: WindowID] = [:]

    init(pid: ProcessID) {
        self.pid = pid
    }

    /// Every window being tracked.
    var trackedWindows: [Element] {
        Array(windowIDs.keys)
    }

    /// The ID a tracked window had when it was registered.
    func windowID(of element: Element) -> WindowID? {
        windowIDs[element]
    }

    /// Starts tracking a window, such as one found when the observer attaches.
    ///
    /// - Returns: False if the window was already tracked; its ID is unchanged.
    @discardableResult
    mutating func track(_ element: Element, as id: WindowID) -> Bool {
        guard windowIDs[element] == nil else { return false }
        windowIDs[element] = id
        return true
    }

    /// Stops tracking one window.
    ///
    /// - Returns: The window's ID, or nil if it wasn't tracked.
    mutating func untrack(_ element: Element) -> WindowID? {
        windowIDs.removeValue(forKey: element)
    }

    /// Stops tracking every window, for when the observer detaches.
    ///
    /// - Returns: Every window that was tracked, with its ID: the elements so
    ///   their notifications can be unregistered, and the IDs so their
    ///   closing can be reported when the app quits.
    mutating func untrackAll() -> [Element: WindowID] {
        defer { windowIDs.removeAll() }
        return windowIDs
    }

    /// Updates the registry for one notification and says what it means.
    ///
    /// - Parameters:
    ///   - notification: What happened.
    ///   - element: The element the callback received: always a window for the
    ///     notifications Ruta registers, except that the focused window can
    ///     change to "none".
    ///   - resolveID: Reads the element's window ID from Accessibility. Only
    ///     called for elements the registry doesn't know, never for a destroyed
    ///     one. Returns nil when the element has no window ID.
    mutating func handle(
        _ notification: AXNotification,
        from element: Element,
        resolveID: () -> WindowID?
    ) -> Outcome {
        switch notification {
        case .windowCreated:
            // Some apps announce the same window twice; report it once.
            guard windowIDs[element] == nil, let id = resolveID() else { return .ignored }
            windowIDs[element] = id
            return Outcome(event: .windowCreated(id, pid), newWindow: element)

        case .focusedWindowChanged:
            if let id = windowIDs[element] {
                return Outcome(event: .focusedWindowChanged(id, pid))
            }
            guard let id = resolveID() else {
                return Outcome(event: .focusedWindowChanged(nil, pid))
            }
            // A focused window the registry missed: the app never announced it,
            // or its ID wasn't readable yet when it was created. Adopt it now.
            // Marking always targets the focused window, so this guarantees a
            // marked window is one whose closing Ruta will hear about.
            windowIDs[element] = id
            return Outcome(event: .focusedWindowChanged(id, pid), newWindow: element)

        case .elementDestroyed:
            guard let id = windowIDs.removeValue(forKey: element) else { return .ignored }
            return Outcome(event: .windowDestroyed(id))

        case .windowMoved:
            return reportChange(to: element, as: SystemEvent.windowMoved, resolveID: resolveID)
        case .windowResized:
            return reportChange(to: element, as: SystemEvent.windowResized, resolveID: resolveID)
        case .windowMiniaturized:
            return reportChange(to: element, as: SystemEvent.windowMinimized, resolveID: resolveID)
        case .windowDeminiaturized:
            return reportChange(to: element, as: SystemEvent.windowDeminimized, resolveID: resolveID)
        }
    }

    /// The outcome for a notification about a change to a live window.
    ///
    /// - Parameter makeEvent: The event case to report, such as
    ///   `SystemEvent.windowMoved`. An enum case with a payload is also a
    ///   function from that payload to the enum.
    private func reportChange(
        to element: Element,
        as makeEvent: (WindowID) -> SystemEvent,
        resolveID: () -> WindowID?
    ) -> Outcome {
        // The window is alive, so if the registry misses it, asking is safe.
        guard let id = windowIDs[element] ?? resolveID() else { return .ignored }
        return Outcome(event: makeEvent(id))
    }
}

extension WindowTracker.Outcome {
    /// An outcome that publishes `event` and registers nothing.
    init(event: SystemEvent?) {
        self.init(event: event, newWindow: nil)
    }
}
