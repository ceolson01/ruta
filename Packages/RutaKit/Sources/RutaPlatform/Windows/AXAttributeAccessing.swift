import CoreGraphics
import RutaCore
import os

private let log = Logger.ruta(.ax)

/// Something whose Accessibility attributes Ruta can read and write.
///
/// In the app this is always an ``AXElement``. The protocol exists so the
/// order-sensitive procedures built on top of it (moving a window, suspending
/// `AXEnhancedUserInterface`) can run in tests against a fake that records
/// every call and imitates how real apps resist, without Accessibility
/// permission or another app to talk to.
///
/// The requirements are exactly ``AXElement``'s own methods, so `AXElement`
/// conforms without any extra code.
protocol AXAttributeAccessing {
    /// Reads an attribute. Returns nil when the element has no such attribute or no value for it.
    @AXActor
    func value<Value>(of attribute: AXAttribute<Value>) throws(AXFailure) -> Value?

    /// Writes an attribute.
    @AXActor
    func set<Value>(_ attribute: AXAttribute<Value>, to newValue: Value) throws(AXFailure)

    /// The element's frame in global display coordinates. Nil if it has no position or size.
    @AXActor
    func frame() throws(AXFailure) -> CGRect?
}

extension AXElement: AXAttributeAccessing {}

extension AXAttributeAccessing {
    /// Runs `body` with the app's `AXEnhancedUserInterface` turned off, then
    /// turns it back on if it was on.
    ///
    /// Assistive apps (VoiceOver, some window managers and automation tools)
    /// switch this attribute on. While it's on, many apps animate every frame
    /// change, so a move that sets the size and then the position lands while
    /// the first animation is still running and the window ends up in the
    /// wrong place. Turning it off for the move avoids that.
    ///
    /// Restoring happens in a `defer`, so it runs however `body` exits. A
    /// failure to read or write the attribute is logged and otherwise ignored:
    /// the move is still worth attempting without it.
    ///
    /// Call this on an app element; the attribute belongs to the app.
    @AXActor
    func withEnhancedUserInterfaceSuspended<Output, Failure: Error>(
        _ body: () throws(Failure) -> Output
    ) throws(Failure) -> Output {
        let wasOn: Bool
        do {
            wasOn = try value(of: .enhancedUserInterface) ?? false
        } catch {
            log.debug("Couldn't read AXEnhancedUserInterface: \(String(describing: error), privacy: .public)")
            wasOn = false
        }
        guard wasOn else { return try body() }

        setEnhancedUserInterface(false)
        defer { setEnhancedUserInterface(true) }
        return try body()
    }

    @AXActor
    private func setEnhancedUserInterface(_ isOn: Bool) {
        do {
            try set(.enhancedUserInterface, to: isOn)
        } catch {
            log.error(
                "Couldn't set AXEnhancedUserInterface to \(isOn): \(String(describing: error), privacy: .public)")
        }
    }
}
