import ApplicationServices
import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

/// A stand-in for an Accessibility window or app element that records every
/// call and imitates how real windows resist being moved.
///
/// - Sizes pass through ``acceptsSize`` (an app's own rules, such as a
///   terminal's character cells), then are clamped to the display the
///   window is on *at that moment*, the way macOS clamps real windows.
/// - Any attribute can be made to fail on read or write.
@AXActor
final class FakeElement: AXAttributeAccessing {
    enum Call: Hashable {
        case setSize(CGSize)
        case setPosition(CGPoint)
        case readFrame
        case readEnhancedUserInterface
        case setEnhancedUserInterface(Bool)
    }

    private(set) var calls: [Call] = []
    var position: CGPoint
    var size: CGSize
    /// The app's own size rules, applied to every requested size.
    var acceptsSize: @Sendable (CGSize) -> CGSize = { $0 }
    /// Display frames. A size is clamped to the one containing ``position``.
    var displays: [CGRect] = []
    /// False for a window that reports no position or size.
    var reportsFrame = true
    var enhancedUserInterface: Bool?
    /// Failures thrown when an attribute is written, by attribute name.
    var writeFailures: [String: AXFailure] = [:]
    /// Failures thrown when an attribute is read, by attribute name.
    var readFailures: [String: AXFailure] = [:]

    init(frame: CGRect = CGRect(x: 0, y: 0, width: 400, height: 300)) {
        position = frame.origin
        size = frame.size
    }

    var currentFrame: CGRect { CGRect(origin: position, size: size) }

    func value<Value>(of attribute: AXAttribute<Value>) throws(AXFailure) -> Value? {
        switch attribute.name {
        case AXAttribute<Bool>.enhancedUserInterface.name:
            calls.append(.readEnhancedUserInterface)
            if let failure = readFailures[attribute.name] { throw failure }
            return enhancedUserInterface as? Value
        default:
            Issue.record("Unexpected read of \(attribute.name)")
            return nil
        }
    }

    func set<Value>(_ attribute: AXAttribute<Value>, to newValue: Value) throws(AXFailure) {
        switch (attribute.name, newValue) {
        case (kAXSizeAttribute, let requested as CGSize):
            calls.append(.setSize(requested))
            if let failure = writeFailures[attribute.name] { throw failure }
            size = clampedToCurrentDisplay(acceptsSize(requested))
        case (kAXPositionAttribute, let origin as CGPoint):
            calls.append(.setPosition(origin))
            if let failure = writeFailures[attribute.name] { throw failure }
            position = origin
        case (AXAttribute<Bool>.enhancedUserInterface.name, let isOn as Bool):
            calls.append(.setEnhancedUserInterface(isOn))
            if let failure = writeFailures[attribute.name] { throw failure }
            enhancedUserInterface = isOn
        default:
            Issue.record("Unexpected write of \(attribute.name)")
        }
    }

    func frame() throws(AXFailure) -> CGRect? {
        calls.append(.readFrame)
        if let failure = readFailures["frame"] { throw failure }
        return reportsFrame ? currentFrame : nil
    }

    private func clampedToCurrentDisplay(_ size: CGSize) -> CGSize {
        guard let display = displays.first(where: { $0.contains(position) }) else { return size }
        return CGSize(width: min(size.width, display.width), height: min(size.height, display.height))
    }
}
