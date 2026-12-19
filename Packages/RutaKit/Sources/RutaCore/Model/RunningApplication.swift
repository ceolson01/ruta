/// A regular app that is currently running (one that appears in the Dock).
public struct RunningApplication: Hashable, Sendable, Identifiable {
    public let pid: ProcessID
    /// Nil for the rare app without a bundle, such as a bare executable.
    public let bundleID: String?
    public let name: String

    public var id: ProcessID { pid }

    public init(pid: ProcessID, bundleID: String?, name: String) {
        self.pid = pid
        self.bundleID = bundleID
        self.name = name
    }
}
