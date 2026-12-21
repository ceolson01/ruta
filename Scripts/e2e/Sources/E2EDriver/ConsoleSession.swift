import CoreGraphics

/// The login session on this Mac's screen: whether anyone can see windows on
/// it right now.
///
/// The harness needs that before it starts. While the screen is locked, macOS
/// reports every window as hidden (its occlusion state never says visible), so
/// the host would never say it's ready, and the run would end in a timeout
/// that doesn't say why. Checking first turns that into a plain "unlock it".
enum ConsoleSession {
    /// Whether the screen is locked (the lock screen or the screen saver's
    /// password prompt is up).
    ///
    /// `CGSessionCopyCurrentDictionary` is public, but the key isn't: Apple
    /// doesn't document `CGSSessionScreenIsLocked`, though it's been there
    /// since macOS 10.x and other tools read it the same way. If a future
    /// macOS drops it, this says "not locked", and the run goes on as it did
    /// before this check: no worse, just a less helpful timeout.
    static var isScreenLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
