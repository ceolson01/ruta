import RutaCore

/// Remembers the last Accessibility access level that was reported, so
/// listeners only hear about real changes.
///
/// Ruta re-checks access on every hint that it *might* have changed: the
/// `com.apple.accessibility.api` notification, an app becoming active, the
/// monitor starting. Most of those checks find the same level as last time.
/// This filter is what turns a series of checks into a series of changes.
struct AccessChangeFilter: Sendable {
    /// The level most recently let through, or nil before the first one.
    private(set) var lastReported: AccessibilityAccess?

    /// - Parameter lastReported: A level the listener already has, if any, so
    ///   the same level isn't reported to it twice.
    init(lastReported: AccessibilityAccess? = nil) {
        self.lastReported = lastReported
    }

    /// Records a freshly checked level and says whether to report it.
    ///
    /// - Returns: True when `access` differs from the last level let through
    ///   (the first level always does). The filter then remembers `access`.
    mutating func shouldReport(_ access: AccessibilityAccess) -> Bool {
        guard access != lastReported else { return false }
        lastReported = access
        return true
    }
}
