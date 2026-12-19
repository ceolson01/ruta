/// Remembers the last Accessibility trust value that was reported, so listeners
/// only hear about real changes.
///
/// Ruta re-checks trust on every hint that it *might* have changed: the
/// `com.apple.accessibility.api` notification, Ruta becoming active, the monitor
/// starting. Most of those checks find the same value as last time. This filter
/// is what turns a series of checks into a series of changes.
struct TrustChangeFilter: Sendable {
    /// The value most recently let through, or nil before the first one.
    private(set) var lastReported: Bool?

    /// - Parameter lastReported: A value the listener already has, if any, so
    ///   the same value isn't reported to it twice.
    init(lastReported: Bool? = nil) {
        self.lastReported = lastReported
    }

    /// Records a freshly checked value and says whether to report it.
    ///
    /// - Returns: True when `value` differs from the last value let through
    ///   (the first value always does). The filter then remembers `value`.
    mutating func shouldReport(_ value: Bool) -> Bool {
        guard value != lastReported else { return false }
        lastReported = value
        return true
    }
}
