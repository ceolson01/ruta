import Foundation

/// Ruta's debug dump, as far as the end-to-end checks read it.
///
/// This is deliberately its own copy of the types rather than a dependency on
/// the app's: the dump is the contract between the two, documented in
/// `docs/debug-dump.md`, and a test that shares the app's types would never
/// notice the contract change. Keys the checks don't need are left out, and
/// unknown keys are ignored, so the dump can grow without breaking this.
public struct Dump: Decodable, Sendable {
    /// The versions of the format these types understand: the current one
    /// and the next. A version bump (for example, a `skippedWindows` field)
    /// means the app added something; fields this harness doesn't read are
    /// ignored, so it's safe to read both. A version past these is refused,
    /// because it may have changed what the fields mean.
    public static let supportedSchemaVersions = 1...2

    public let schemaVersion: Int
    /// `none`, `someApps` or `allApps`.
    public let accessibility: String
    public let displays: [Display]
    public let frontmostApp: App?
    public let focusedWindowID: Int?
    /// Eligible windows on the current Space, front to back.
    public let windows: [Window]
    public let lastCommand: Command?
    public let lastLayout: Layout?

    /// Decodes dump file contents.
    public static func decode(_ data: Data) throws -> Dump {
        let dump = try JSONDecoder().decode(Dump.self, from: data)
        guard supportedSchemaVersions.contains(dump.schemaVersion) else {
            throw DumpError.unsupportedSchema(dump.schemaVersion)
        }
        return dump
    }

    /// The windows owned by the app with `bundleID`, in the dump's order.
    public func windows(ownedBy bundleID: String) -> [Window] {
        windows.filter { $0.app.bundleID == bundleID }
    }

    /// The display a window sits on: the one containing the window's centre,
    /// else the primary display, else the first.
    public func display(containing frame: Rect) -> Display? {
        displays.first { $0.frame.contains(x: frame.midX, y: frame.midY) }
            ?? displays.first(where: \.isPrimary) ?? displays.first
    }

    public struct Display: Decodable, Sendable {
        public let id: Int
        public let isPrimary: Bool
        public let frame: Rect
        /// The display without the menu bar and the Dock.
        public let visibleFrame: Rect
    }

    public struct App: Decodable, Sendable {
        public let pid: Int
        public let bundleID: String?
        public let name: String
    }

    public struct Window: Decodable, Sendable {
        public let id: Int
        public let app: App
        public let title: String
        public let frame: Rect
        public let isFocused: Bool
    }

    public struct Command: Decodable, Sendable {
        public let command: String
        public let outcome: String
        public let summary: String
    }

    public struct Layout: Decodable, Sendable {
        public let command: String
        public let shape: Shape?
        public let variant: Int
        public let placements: [Placement]
    }

    public struct Shape: Decodable, Equatable, Sendable, CustomStringConvertible {
        public let rows: Int
        public let columns: Int

        public init(rows: Int, columns: Int) {
            self.rows = rows
            self.columns = columns
        }

        public var description: String { "\(rows)×\(columns)" }
    }

    public struct Placement: Decodable, Sendable {
        public let windowID: Int
        public let target: Rect
        public let actualFrame: Rect?
        /// Why the window didn't move; nil when it did.
        public let failure: String?
    }
}

public enum DumpError: Error, CustomStringConvertible {
    case unsupportedSchema(Int)

    public var description: String {
        switch self {
        case .unsupportedSchema(let version):
            "The dump is schema version \(version); this harness reads versions \(Dump.supportedSchemaVersions.lowerBound) to \(Dump.supportedSchemaVersions.upperBound)."
        }
    }
}
