import ApplicationServices
import CoreGraphics
import Foundation

/// A typed Accessibility attribute, such as a window's position or title.
///
/// Accessibility returns every value as an untyped `CFTypeRef`. An
/// `AXAttribute` pairs an attribute's name with how to convert its value, so
/// call sites read `try window.value(of: .position)` and get a `CGPoint`.
public struct AXAttribute<Value>: Sendable {
    /// The attribute's name, for example `kAXPositionAttribute`.
    public let name: String
    /// Converts the raw Accessibility value into `Value`, or nil if it has the wrong type.
    let decode: @Sendable (CFTypeRef) -> Value?
    /// Converts `Value` into a raw Accessibility value for writing.
    let encode: @Sendable (Value) -> CFTypeRef?

    /// Creates an attribute from its name and the two conversions.
    public init(
        _ name: String,
        decode: @escaping @Sendable (CFTypeRef) -> Value?,
        encode: @escaping @Sendable (Value) -> CFTypeRef?
    ) {
        self.name = name
        self.decode = decode
        self.encode = encode
    }
}

// MARK: - Attributes Ruta uses

extension AXAttribute where Value == String {
    /// What kind of element this is, such as `AXWindow`.
    public static var role: Self { .string(kAXRoleAttribute) }
    /// A finer kind within the role, such as `AXStandardWindow`, to tell real windows from palettes and dialogs.
    public static var subrole: Self { .string(kAXSubroleAttribute) }
    /// The element's title, which for a window is its title bar text.
    public static var title: Self { .string(kAXTitleAttribute) }

    static func string(_ name: String) -> Self {
        Self(name, decode: { $0 as? String }, encode: { $0 as CFString })
    }
}

extension AXAttribute where Value == Bool {
    /// Whether the window is minimized into the Dock.
    public static var minimized: Self { .bool(kAXMinimizedAttribute) }
    /// Not in the public headers, but every standard window supports it.
    public static var fullScreen: Self { .bool("AXFullScreen") }
    /// Set by assistive apps. When it's on, apps animate window changes and
    /// Ruta's moves land in the wrong place, so Ruta turns it off while moving.
    public static var enhancedUserInterface: Self { .bool("AXEnhancedUserInterface") }
    /// Whether the app is the frontmost one.
    public static var frontmost: Self { .bool(kAXFrontmostAttribute) }
    /// Whether the window is its app's main window.
    public static var main: Self { .bool(kAXMainAttribute) }

    static func bool(_ name: String) -> Self {
        Self(name, decode: { ($0 as? NSNumber)?.boolValue }, encode: { $0 ? kCFBooleanTrue : kCFBooleanFalse })
    }
}

extension AXAttribute where Value == CGPoint {
    /// The top-left corner, in global display coordinates.
    public static var position: Self {
        Self(
            kAXPositionAttribute,
            decode: { AXValueConversion.decode($0, as: .cgPoint, default: CGPoint.zero) },
            encode: { AXValueConversion.encode($0, as: .cgPoint) }
        )
    }
}

extension AXAttribute where Value == CGSize {
    /// The window's width and height.
    public static var size: Self {
        Self(
            kAXSizeAttribute,
            decode: { AXValueConversion.decode($0, as: .cgSize, default: CGSize.zero) },
            encode: { AXValueConversion.encode($0, as: .cgSize) }
        )
    }
}

extension AXAttribute where Value == AXElement {
    /// An app's focused window.
    public static var focusedWindow: Self { .element(kAXFocusedWindowAttribute) }
    /// An app's main window, which can differ from its focused window.
    public static var mainWindow: Self { .element(kAXMainWindowAttribute) }
    /// The frontmost app, read from the system-wide element.
    public static var focusedApplication: Self { .element(kAXFocusedApplicationAttribute) }

    static func element(_ name: String) -> Self {
        Self(name, decode: AXElement.init(cfValue:), encode: { $0.raw })
    }
}

extension AXAttribute where Value == [AXElement] {
    /// Every window of an app, including minimized ones.
    public static var windows: Self {
        Self(
            kAXWindowsAttribute,
            decode: { value in
                (value as? [AnyObject])?.compactMap { AXElement(cfValue: $0) }
            },
            encode: { $0.map(\.raw) as CFArray }
        )
    }
}

// MARK: - AXValue conversion

/// Converts between Core Graphics structs and the `AXValue` boxes Accessibility uses for them.
enum AXValueConversion {
    static func decode<T: BitwiseCopyable>(_ value: CFTypeRef, as type: AXValueType, default initial: T) -> T? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        // Safe: the type ID check above proves `value` is an AXValue.
        let axValue = unsafeDowncast(value, to: AXValue.self)
        guard AXValueGetType(axValue) == type else { return nil }
        var result = initial
        return AXValueGetValue(axValue, type, &result) ? result : nil
    }

    static func encode<T: BitwiseCopyable>(_ value: T, as type: AXValueType) -> CFTypeRef? {
        var copy = value
        return AXValueCreate(type, &copy)
    }
}
