import Testing

@testable import RutaCore

@Suite("macOS's own tiling: which switches clash with snap areas")
struct SystemTilingSettingTests {
    let allOn = Set(SystemTilingSetting.allCases)

    @Test("With every zone on, both switches clash, in System Settings' order")
    func everyZone() {
        let snapAreas = SnapAreaOptions(isEnabled: true, enabledZones: Set(SnapZone.allCases))
        #expect(snapAreas.clashes(with: allOn) == [.sideEdges, .menuBar])
    }

    @Test("A switch that's off doesn't clash")
    func switchOff() {
        let snapAreas = SnapAreaOptions(isEnabled: true, enabledZones: Set(SnapZone.allCases))
        #expect(snapAreas.clashes(with: [.menuBar]) == [.menuBar])
        #expect(snapAreas.clashes(with: []).isEmpty)
    }

    @Test("With snap areas off, nothing clashes")
    func snapAreasOff() {
        let snapAreas = SnapAreaOptions(isEnabled: false, enabledZones: Set(SnapZone.allCases))
        #expect(snapAreas.clashes(with: allOn).isEmpty)
    }

    @Test("Only the top edge meets the menu bar switch")
    func topEdgeOnly() {
        let snapAreas = SnapAreaOptions(isEnabled: true, enabledZones: [.topEdge])
        #expect(snapAreas.clashes(with: allOn) == [.menuBar])
    }

    @Test("Side edges and corners meet the side edge switch", arguments: SnapZone.allCases.filter { $0 != .topEdge })
    func sideZones(zone: SnapZone) {
        let snapAreas = SnapAreaOptions(isEnabled: true, enabledZones: [zone])
        #expect(snapAreas.clashes(with: allOn) == [.sideEdges])
    }

    @Test("With every zone off, nothing clashes")
    func noZones() {
        let snapAreas = SnapAreaOptions(isEnabled: true, enabledZones: [])
        #expect(snapAreas.clashes(with: allOn).isEmpty)
    }
}
