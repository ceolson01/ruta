/// A regular app that is currently running (one that appears in the Dock).
public struct RunningApplication: Hashable, Sendable, Identifiable {
    /// The process identifier, which also identifies the app in ``id``.
    public let pid: ProcessID
    /// Nil for the rare app without a bundle, such as a bare executable.
    public let bundleID: String?
    /// The localized name shown to the user.
    public let name: String

    /// Identity for SwiftUI lists: the process, since bundle IDs can be missing or shared.
    public var id: ProcessID { pid }

    /// Creates a running application value.
    public init(pid: ProcessID, bundleID: String?, name: String) {
        self.pid = pid
        self.bundleID = bundleID
        self.name = name
    }
}
