import ApplicationServices
import RutaCore

/// An Accessibility call that failed, mapped from `AXError` to the cases Ruta
/// handles differently.
public enum AXFailure: Error, Hashable, Sendable, CustomStringConvertible {
    /// Accessibility access is denied (`kAXErrorAPIDisabled`): for every app,
    /// or, since macOS 27.3 where access can be allowed per app, for the app
    /// this element belongs to.
    case notTrusted
    /// The element no longer exists: the window closed or the app quit
    /// (`kAXErrorInvalidUIElement`).
    case elementGone
    /// The app didn't answer in time (`kAXErrorCannotComplete`). It may be busy
    /// or hung.
    case appUnresponsive
    /// The element doesn't have this attribute or action.
    case unsupported
    /// The value was rejected (`kAXErrorIllegalArgument`), for example a size
    /// a window can't take.
    case illegalArgument
    /// Any other error, with its raw `AXError` code for the logs.
    case other(code: Int32)

    /// Maps an `AXError`. Don't pass `.success`, `.noValue`, or
    /// `.attributeUnsupported` from a read; callers treat those as "no value".
    public init(_ error: AXError) {
        switch error {
        case .apiDisabled: self = .notTrusted
        case .invalidUIElement, .invalidUIElementObserver: self = .elementGone
        case .cannotComplete: self = .appUnresponsive
        case .attributeUnsupported, .actionUnsupported, .notificationUnsupported, .parameterizedAttributeUnsupported:
            self = .unsupported
        case .illegalArgument: self = .illegalArgument
        default: self = .other(code: error.rawValue)
        }
    }

    /// A short description for logs.
    public var description: String {
        switch self {
        case .notTrusted: "access denied"
        case .elementGone: "element gone"
        case .appUnresponsive: "app unresponsive"
        case .unsupported: "unsupported"
        case .illegalArgument: "illegal argument"
        case .other(let code): "AXError \(code)"
        }
    }

    /// The same failure as RutaCore's ``WindowMoveFailure``.
    public var moveFailure: WindowMoveFailure {
        switch self {
        case .notTrusted: .notPermitted
        case .elementGone: .windowGone
        case .appUnresponsive: .appUnresponsive
        case .unsupported, .illegalArgument: .notMovable
        case .other(let code): .other("AXError \(code)")
        }
    }
}
