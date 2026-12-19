import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Grouping placements by app")
struct WindowPlacementBatchesTests {
    typealias F = WindowFixtures

    static let rutaPID: ProcessID = 1
    let owners: [WindowID: ProcessID] = [
        F.id(1): F.safari.pid,
        F.id(2): F.terminal.pid,
        F.id(3): F.safari.pid,
        F.id(4): rutaPID,
    ]

    @Test("Placements are grouped by owner, apps in first-appearance order, windows in plan order")
    func groups() {
        let plan = LayoutPlan([F.placement(2), F.placement(3), F.placement(1)])

        let batches = PlacementBatches(plan: plan, owners: owners, excluding: Self.rutaPID)

        #expect(
            batches.batches == [
                PlacementBatches.Batch(pid: F.terminal.pid, placements: [F.placement(2)]),
                PlacementBatches.Batch(pid: F.safari.pid, placements: [F.placement(3), F.placement(1)]),
            ])
        #expect(batches.unowned.isEmpty)
        #expect(batches.refused.isEmpty)
    }

    @Test("Windows the window server doesn't know are set aside as gone")
    func unowned() {
        let plan = LayoutPlan([F.placement(1), F.placement(99)])
        let batches = PlacementBatches(plan: plan, owners: owners, excluding: Self.rutaPID)
        #expect(batches.unowned == [F.placement(99)])
        #expect(batches.batches.map(\.pid) == [F.safari.pid])
    }

    @Test("Ruta's own windows are refused")
    func refusesRuta() {
        let plan = LayoutPlan([F.placement(4), F.placement(2)])
        let batches = PlacementBatches(plan: plan, owners: owners, excluding: Self.rutaPID)
        #expect(batches.refused == [F.placement(4)])
        #expect(batches.batches.map(\.pid) == [F.terminal.pid])
    }

    @Test("An empty plan gives no batches")
    func emptyPlan() {
        let batches = PlacementBatches(plan: LayoutPlan(), owners: owners, excluding: Self.rutaPID)
        #expect(batches == PlacementBatches(plan: LayoutPlan(), owners: [:], excluding: Self.rutaPID))
        #expect(batches.batches.isEmpty)
    }
}

@Suite("Recording apply outcomes")
struct WindowApplyReportTests {
    typealias F = WindowFixtures

    @Test("A failing report gives every planned window the same failure")
    func failingPlan() {
        let report = ApplyReport(failing: LayoutPlan([F.placement(1), F.placement(2)]), with: .notPermitted)
        #expect(report.outcomes == [F.id(1): .failed(.notPermitted), F.id(2): .failed(.notPermitted)])
        #expect(report.actualFrames.isEmpty)
    }

    @Test("Recording adds outcomes without disturbing earlier ones")
    func recordAdds() {
        let frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        var report = ApplyReport(outcomes: [F.id(1): .placed(actualFrame: frame)])
        report.record([F.placement(2)], as: .failed(.windowGone))
        #expect(report.outcomes == [F.id(1): .placed(actualFrame: frame), F.id(2): .failed(.windowGone)])
    }
}
