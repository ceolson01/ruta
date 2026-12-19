import CoreGraphics

/// A window's stable identity: its Quartz window number (`CGWindowID`).
///
/// Accessibility elements (`AXUIElement`) aren't stable across calls, so Ruta
/// identifies windows by this number instead. RutaPlatform maps between the two.
public struct WindowID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public var description: String { "window#\(rawValue)" }
}

/// A Quartz display identifier (`CGDirectDisplayID`).
public struct DisplayID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public var description: String { "display#\(rawValue)" }
}

/// A Unix process identifier (`pid_t`).
public typealias ProcessID = Int32
