import ApplicationServices
import CoreGraphics
import RutaCore

/// A reference to one Accessibility element: an app, a window, or a control
/// inside a window.
///
/// Every call that talks to another app is isolated to ``AXActor``, so the
/// compiler guarantees Accessibility IPC never runs on the main thread.
public struct AXElement: @unchecked Sendable, Hashable, CustomStringConvertible {
    // @unchecked Sendable is safe here: an AXUIElement is an immutable
    // CoreFoundation reference. It only names an element inside another
    // process and holds no mutable state of its own. The Accessibility client
    // API may be called from any thread, and Ruta makes every call on AXActor
    // anyway.
    /// The underlying CoreFoundation element, for calls this wrapper doesn't cover.
    public let raw: AXUIElement

    /// Wraps an existing `AXUIElement`.
    public init(_ raw: AXUIElement) {
        self.raw = raw
    }

    /// Wraps a value read from Accessibility, if it is an element.
    init?(cfValue: CFTypeRef) {
        guard CFGetTypeID(cfValue) == AXUIElementGetTypeID() else { return nil }
        // Safe: the type ID check above proves `cfValue` is an AXUIElement.
        self.init(unsafeDowncast(cfValue, to: AXUIElement.self))
    }

    /// The element for a running app. Creating it doesn't talk to the app.
    public static func application(pid: ProcessID) -> AXElement {
        AXElement(AXUIElementCreateApplication(pid))
    }

    /// The system-wide element, for asking which app is focused.
    public static func systemWide() -> AXElement {
        AXElement(AXUIElementCreateSystemWide())
    }

    // Two references to the same element compare equal, even when they are
    // different objects, so Hashable goes through CoreFoundation.
    /// Whether both references name the same element.
    public static func == (lhs: AXElement, rhs: AXElement) -> Bool {
        CFEqual(lhs.raw, rhs.raw)
    }

    /// Hashes the element identity, consistent with ``==(_:_:)``.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(raw))
    }

    /// A short form for logs; the hash tells elements apart without exposing pointers.
    public var description: String {
        "AXElement(\(CFHash(raw)))"
    }
}

// MARK: - Calls that talk to the element's app

extension AXElement {
    /// The process that owns this element.
    @AXActor
    public func pid() throws(AXFailure) -> ProcessID {
        var pid: pid_t = 0
        let error = AXUIElementGetPid(raw, &pid)
        guard error == .success else { throw AXFailure(error) }
        return pid
    }

    /// How long Ruta waits for another app to answer an Accessibility call
    /// before giving up with ``AXFailure/appUnresponsive``. The system default
    /// is about 6 seconds, long enough for one hung app to stall every hotkey,
    /// because all AX calls share one thread. ``AXActor`` sets this for the
    /// whole process when its thread starts; nothing else needs to.
    public static let messagingTimeout: Float = 0.5

    /// Sets the messaging timeout for this element object only: not for other
    /// references to the same element, and not for an app's windows. The
    /// process-wide timeout is already set by ``AXActor``, so use this only
    /// to give one element a different limit.
    @AXActor
    public func setMessagingTimeout(_ seconds: Float) throws(AXFailure) {
        let error = AXUIElementSetMessagingTimeout(raw, seconds)
        guard error == .success else { throw AXFailure(error) }
    }

    /// Reads an attribute. Returns nil when the element has no such attribute
    /// or no value for it.
    @AXActor
    public func value<Value>(of attribute: AXAttribute<Value>) throws(AXFailure) -> Value? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(raw, attribute.name as CFString, &value)
        switch error {
        case .success:
            return value.flatMap(attribute.decode)
        case .noValue, .attributeUnsupported:
            return nil
        default:
            throw AXFailure(error)
        }
    }

    /// Writes an attribute.
    @AXActor
    public func set<Value>(_ attribute: AXAttribute<Value>, to newValue: Value) throws(AXFailure) {
        guard let encoded = attribute.encode(newValue) else { throw .illegalArgument }
        let error = AXUIElementSetAttributeValue(raw, attribute.name as CFString, encoded)
        guard error == .success else { throw AXFailure(error) }
    }

    /// Whether an attribute can be written, for example a window's size.
    @AXActor
    public func isSettable<Value>(_ attribute: AXAttribute<Value>) throws(AXFailure) -> Bool {
        var settable = DarwinBoolean(false)
        let error = AXUIElementIsAttributeSettable(raw, attribute.name as CFString, &settable)
        switch error {
        case .success: return settable.boolValue
        case .noValue, .attributeUnsupported: return false
        default: throw AXFailure(error)
        }
    }

    /// The element's frame in global display coordinates, from its position
    /// and size. Nil if either is missing.
    @AXActor
    public func frame() throws(AXFailure) -> CGRect? {
        guard let position = try value(of: .position), let size = try value(of: .size) else {
            return nil
        }
        return CGRect(origin: position, size: size)
    }
}
