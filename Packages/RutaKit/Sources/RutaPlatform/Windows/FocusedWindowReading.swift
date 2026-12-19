import RutaCore

/// What reading the frontmost app's focused window produced.
///
/// ``AXWindowReader`` does the Accessibility reading and reports it as this
/// plain value; ``focusedWindow()`` then decides what the query answers. The
/// split keeps that decision a pure function that tests can check without
/// Accessibility.
enum FocusedWindowReading: Hashable, Sendable {
    /// The app answered. Nil when it has no focused window, or that window
    /// isn't eligible for layout.
    case read(WindowSnapshot?)
    /// The app couldn't be read. The failure has already been logged.
    case failed(RunningApplication, AXFailure)
}

extension FocusedWindowReading {
    /// The answer to ``WindowProviding/focusedWindow()``.
    ///
    /// Most failures mean there's simply no focused window to work with: the
    /// app is hung, or the window closed while Ruta read it. An app that
    /// refuses Ruta's requests is different. With Accessibility allowed only
    /// for some apps, the user can fix it by allowing this one, and the
    /// command they just gave is about it, so the error names the app rather
    /// than nothing happening.
    ///
    /// - Throws: ``WindowQueryError/accessDenied(_:)`` when the app refuses Ruta.
    func focusedWindow() throws(WindowQueryError) -> WindowSnapshot? {
        switch self {
        case .read(let window): window
        case .failed(let app, .notTrusted): throw .accessDenied(app)
        case .failed: nil
        }
    }
}
