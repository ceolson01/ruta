import AppKit
import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Input: mouse events and the window under the pointer")
struct InputTests {
    // MARK: Mouse events

    @Test("The left button's three events become mouse events, in global coordinates")
    func leftButtonEvents() {
        // 100 points up from the bottom of a 1080-point primary display.
        let appKit = CGPoint(x: 300, y: 100)
        let global = CGPoint(x: 300, y: 980)
        #expect(MouseEvent(.leftMouseDown, at: appKit, primaryDisplayHeight: 1080) == .pressed(global))
        #expect(MouseEvent(.leftMouseDragged, at: appKit, primaryDisplayHeight: 1080) == .dragged(global))
        #expect(MouseEvent(.leftMouseUp, at: appKit, primaryDisplayHeight: 1080) == .released(global))
    }

    @Test(
        "Every other event is no mouse event",
        arguments: [
            NSEvent.EventType.keyDown, .keyUp, .flagsChanged, .rightMouseDown, .otherMouseDragged, .scrollWheel,
        ])
    func otherEvents(type: NSEvent.EventType) {
        #expect(MouseEvent(type, at: .zero, primaryDisplayHeight: 1080) == nil)
    }

    @Test("The monitor watches the left button and nothing from the keyboard")
    func watchedEventsAreMouseOnly() {
        let watched = MouseEventMonitor.watchedEvents
        #expect(watched == [.leftMouseDown, .leftMouseDragged, .leftMouseUp])
        for keyboard: NSEvent.EventTypeMask in [.keyDown, .keyUp, .flagsChanged] {
            #expect(watched.isDisjoint(with: keyboard))
        }
    }

    @Test("Converting a point to AppKit and back gives the same point")
    func pointRoundTrip() {
        let global = CGPoint(x: -400, y: 1200)
        let appKit = CoordinateConversion.appKitPoint(fromGlobal: global, primaryDisplayHeight: 1080)
        #expect(appKit == CGPoint(x: -400, y: -120))
        #expect(CoordinateConversion.globalPoint(fromAppKit: appKit, primaryDisplayHeight: 1080) == global)
    }

    // MARK: The window under the pointer

    /// A dictionary shaped like `CGWindowListCopyWindowInfo`'s.
    static func info(
        number: Int = 42, owner: Int = 100, layer: Int = 0,
        bounds: CGRect? = CGRect(x: 10, y: 40, width: 800, height: 600)
    ) -> [String: Any] {
        var info: [String: Any] = [
            kCGWindowNumber as String: number,
            kCGWindowOwnerPID as String: owner,
            kCGWindowLayer as String: layer,
        ]
        if let bounds {
            info[kCGWindowBounds as String] = bounds.dictionaryRepresentation
        }
        return info
    }

    @Test("An ordinary app window is a hit, with its frame")
    func appWindow() {
        #expect(
            WindowHit(windowInfo: Self.info(), excludingOwner: 1)
                == WindowHit(
                    id: WindowID(rawValue: 42), owner: 100, frame: CGRect(x: 10, y: 40, width: 800, height: 600)))
    }

    @Test("The menu bar, the Dock and floating panels aren't", arguments: [3, 20, 24, 25])
    func otherLayers(layer: Int) {
        #expect(WindowHit(windowInfo: Self.info(layer: layer), excludingOwner: 1) == nil)
    }

    @Test("Ruta's own windows aren't")
    func ownWindow() {
        #expect(WindowHit(windowInfo: Self.info(owner: 100), excludingOwner: 100) == nil)
    }

    @Test("A window without bounds isn't")
    func noBounds() {
        #expect(WindowHit(windowInfo: Self.info(bounds: nil), excludingOwner: 1) == nil)
        var garbled = Self.info()
        garbled[kCGWindowBounds as String] = "not bounds"
        #expect(WindowHit(windowInfo: garbled, excludingOwner: 1) == nil)
    }
}
