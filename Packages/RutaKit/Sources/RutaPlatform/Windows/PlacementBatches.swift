import RutaCore

/// A plan's placements, grouped by the app that owns each window.
///
/// Accessibility reaches a window only through its app, and some per-move
/// work (resolving window numbers, suspending `AXEnhancedUserInterface`) is
/// per app. Grouping first means Ruta talks to each app once per plan and
/// never to an app the plan doesn't involve.
struct PlacementBatches: Hashable, Sendable {
    /// The placements for one app, in plan order.
    struct Batch: Hashable, Sendable {
        let pid: ProcessID
        var placements: [Placement]
    }

    /// One batch per app, in the order each app first appears in the plan.
    private(set) var batches: [Batch] = []
    /// Placements for windows the window server doesn't know. They closed
    /// after the plan was made.
    private(set) var unowned: [Placement] = []
    /// Placements for Ruta's own windows, which Ruta never moves.
    private(set) var refused: [Placement] = []

    /// - Parameters:
    ///   - owners: Each window's owning process, from ``WindowServer/windowOwners()``.
    ///   - ownPID: Ruta's own process.
    init(plan: LayoutPlan, owners: [WindowID: ProcessID], excluding ownPID: ProcessID) {
        var batchIndexes: [ProcessID: Int] = [:]
        for placement in plan.placements {
            guard let pid = owners[placement.windowID] else {
                unowned.append(placement)
                continue
            }
            guard pid != ownPID else {
                refused.append(placement)
                continue
            }
            if let index = batchIndexes[pid] {
                batches[index].placements.append(placement)
            } else {
                batchIndexes[pid] = batches.count
                batches.append(Batch(pid: pid, placements: [placement]))
            }
        }
    }
}
