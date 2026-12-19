import RutaCore

extension ApplyReport {
    /// A report in which every window of `plan` failed the same way.
    init(failing plan: LayoutPlan, with failure: WindowMoveFailure) {
        self.init()
        record(plan.placements, as: .failed(failure))
    }

    /// Records the same outcome for each of `placements`.
    mutating func record(_ placements: [Placement], as outcome: Outcome) {
        for placement in placements {
            outcomes[placement.windowID] = outcome
        }
    }
}
