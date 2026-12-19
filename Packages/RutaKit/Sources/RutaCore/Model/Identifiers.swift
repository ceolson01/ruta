import CoreGraphics

/// A window's stable identity: its Quartz window number (`CGWindowID`).
///
/// Accessibility elements (`AXUIElement`) aren't stable across calls, so Ruta
/// identifies windows by this number instead. RutaPlatform maps between the two.
public struct WindowID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    /// The underlying `CGWindowID`.
    public let rawValue: UInt32

    /// Wraps a Quartz window number.
    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// A readable form for logs, such as `window#42`.
    public var description: String { "window#\(rawValue)" }
}

/// A Quartz display identifier (`CGDirectDisplayID`).
public struct DisplayID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    /// The underlying `CGDirectDisplayID`.
    public let rawValue: UInt32

    /// Wraps a Quartz display identifier.
    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// A readable form for logs, such as `display#1`.
    public var description: String { "display#\(rawValue)" }
}

/// A Unix process identifier (`pid_t`).
public typealias ProcessID = Int32
