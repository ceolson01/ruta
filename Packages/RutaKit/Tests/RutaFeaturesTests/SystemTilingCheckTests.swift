import RutaCore
import Testing

@testable import RutaFeatures

@Suite("macOS's own tiling: the Snap Areas notice")
struct SystemTilingCheckTests {
    let snapAreas = SnapAreaOptions()
    let allOn = Set(SystemTilingSetting.allCases)

    /// A check that has read `enabled` and sent the user to System Settings.
    func checkAfterOpening(with enabled: Set<SystemTilingSetting>) -> SystemTilingCheck {
        var check = SystemTilingCheck()
        check.update(enabled: enabled)
        check.openingSystemSettings(for: snapAreas)
        return check
    }

    @Test("Before the switches are read, there's no notice")
    func notRead() {
        #expect(SystemTilingCheck().stage(for: snapAreas) == nil)
        #expect(!SystemTilingCheck().hasRead)
    }

    @Test("Any read counts as read, though nothing clashes")
    func read() {
        var check = SystemTilingCheck()
        check.update(enabled: [])
        #expect(check.hasRead)
        #expect(check.stage(for: snapAreas) == nil)
    }

    @Test("Switches that clash are listed")
    func clashing() {
        var check = SystemTilingCheck()
        check.update(enabled: allOn)
        #expect(check.stage(for: snapAreas) == .clashing([.sideEdges, .menuBar]))
    }

    @Test("Nothing clashing, no notice")
    func nothingClashing() {
        var check = SystemTilingCheck()
        check.update(enabled: [])
        #expect(check.stage(for: snapAreas) == nil)
    }

    @Test("Snap areas off, no notice")
    func snapAreasOff() {
        var check = SystemTilingCheck()
        check.update(enabled: allOn)
        #expect(check.stage(for: SnapAreaOptions(isEnabled: false)) == nil)
    }

    @Test("Until the user comes back from System Settings, the notice stays as it was")
    func notBackYet() {
        let check = checkAfterOpening(with: allOn)
        #expect(check.stage(for: snapAreas) == .clashing([.sideEdges, .menuBar]))
    }

    @Test("Coming back with every switch off: all set")
    func allOff() {
        var check = checkAfterOpening(with: allOn)
        check.update(enabled: [])
        #expect(check.stage(for: snapAreas) == .allOff)
    }

    @Test("Coming back with one switch still on: one more to go")
    func partlyOff() {
        var check = checkAfterOpening(with: allOn)
        check.update(enabled: [.menuBar])
        #expect(check.stage(for: snapAreas) == .partlyOff([.menuBar]))
    }

    @Test("Coming back with nothing changed: still on")
    func stillOn() {
        var check = checkAfterOpening(with: allOn)
        check.update(enabled: allOn)
        #expect(check.stage(for: snapAreas) == .stillOn([.sideEdges, .menuBar]))
    }

    @Test("Going again after turning one off starts a new visit")
    func secondVisit() {
        var check = checkAfterOpening(with: allOn)
        check.update(enabled: [.menuBar])
        check.openingSystemSettings(for: snapAreas)
        #expect(check.stage(for: snapAreas) == .partlyOff([.menuBar]))
        check.update(enabled: [.menuBar])
        #expect(check.stage(for: snapAreas) == .stillOn([.menuBar]))
        check.update(enabled: [])
        #expect(check.stage(for: snapAreas) == .allOff)
    }

    @Test("A zone turned on in Ruta after the visit is a fresh clash")
    func freshClash() {
        let topOnly = SnapAreaOptions(enabledZones: [.topEdge])
        var check = SystemTilingCheck()
        check.update(enabled: allOn)
        check.openingSystemSettings(for: topOnly)
        check.update(enabled: allOn)
        #expect(check.stage(for: snapAreas) == .clashing([.sideEdges, .menuBar]))
    }

    @Test("Once all set, turning Snap Areas off hides the notice")
    func allSetThenOff() {
        var check = checkAfterOpening(with: allOn)
        check.update(enabled: [])
        #expect(check.stage(for: snapAreas) == .allOff)
        #expect(check.stage(for: SnapAreaOptions(isEnabled: false)) == nil)
    }
}
