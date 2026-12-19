import CoreGraphics
import Foundation
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Window server list")
struct WindowServerListTests {
    /// One dictionary shaped like `CGWindowListCopyWindowInfo`'s, with the
    /// keys Ruta reads plus one it ignores.
    static func info(number: Any, owner: Any = 100, layer: Any = 0) -> [String: Any] {
        [
            kCGWindowNumber as String: number,
            kCGWindowOwnerPID as String: owner,
            kCGWindowLayer as String: layer,
            kCGWindowAlpha as String: 1.0,
        ]
    }

    @Test("Entries are parsed in order, from Swift and Core Foundation numbers alike")
    func parsesInOrder() {
        let entries = WindowServerEntry.entries(fromWindowInfo: [
            Self.info(number: 42, owner: 100, layer: 0),
            Self.info(number: NSNumber(value: 7), owner: NSNumber(value: 200), layer: NSNumber(value: 25)),
        ])
        #expect(
            entries == [
                WindowServerEntry(id: WindowFixtures.id(42), ownerPID: 100, layer: 0),
                WindowServerEntry(id: WindowFixtures.id(7), ownerPID: 200, layer: 25),
            ])
    }

    @Test("Malformed entries are skipped, not fatal")
    func skipsMalformed() {
        var missingLayer = Self.info(number: 3)
        missingLayer[kCGWindowLayer as String] = nil
        let entries = WindowServerEntry.entries(fromWindowInfo: [
            Self.info(number: "not a number"),
            Self.info(number: -1),
            Self.info(number: Int(UInt32.max) + 1),
            Self.info(number: 1, owner: Int(Int32.max) + 1),
            missingLayer,
            [:],
            Self.info(number: 5),
        ])
        #expect(entries.map(\.id) == [WindowFixtures.id(5)])
    }

    @Test("On-screen windows keep only the ordinary layer, front to back")
    func onScreenLayerFilter() {
        let onScreen = OnScreenWindows(entries: [
            WindowServerEntry(id: WindowFixtures.id(1), ownerPID: 1, layer: 25),  // menu bar
            WindowServerEntry(id: WindowFixtures.id(2), ownerPID: 100, layer: 0),
            WindowServerEntry(id: WindowFixtures.id(3), ownerPID: 100, layer: 3),  // floating panel
            WindowServerEntry(id: WindowFixtures.id(4), ownerPID: 200, layer: 0),
        ])
        #expect(onScreen.stackingIndex(of: WindowFixtures.id(2)) == 0)
        #expect(onScreen.stackingIndex(of: WindowFixtures.id(4)) == 1)
        #expect(onScreen.contains(WindowFixtures.id(4)))
        #expect(!onScreen.contains(WindowFixtures.id(1)))
        #expect(!onScreen.contains(WindowFixtures.id(3)))
        #expect(onScreen.stackingIndex(of: WindowFixtures.id(3)) == nil)
    }

    @Test("A repeated window number keeps its frontmost position")
    func repeatedNumber() {
        let onScreen = OnScreenWindows(frontToBack: [WindowFixtures.id(9), WindowFixtures.id(4), WindowFixtures.id(9)])
        #expect(onScreen.stackingIndex(of: WindowFixtures.id(9)) == 0)
    }

    @Test("Owners map every window, on any layer, to its process")
    func owners() {
        let entries = [
            WindowServerEntry(id: WindowFixtures.id(1), ownerPID: 100, layer: 0),
            WindowServerEntry(id: WindowFixtures.id(2), ownerPID: 200, layer: 3),
            WindowServerEntry(id: WindowFixtures.id(1), ownerPID: 999, layer: 0),
        ]
        #expect(entries.owners == [WindowFixtures.id(1): 100, WindowFixtures.id(2): 200])
    }
}
