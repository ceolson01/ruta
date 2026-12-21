import RutaCore
import os

private let log = Logger.ruta(.ax)
private let signposter = OSSignposter.ruta(.ax)

/// Applies layout plans through Accessibility.
///
/// A plan names windows only by number, so the mover first finds each
/// window's app (``WindowServer/windowOwners()``), then asks each involved
/// app for its windows and matches them by number. That lookup is local to
/// one ``apply(_:)`` call and never cached: a cached element can point to a
/// window that has since closed, and Accessibility is the source of truth.
struct AXWindowMover: Sendable {
    /// Ruta's own process, whose windows are never moved.
    let ownPID: ProcessID

    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// Apps are handled one after another, in the order they first appear in
    /// the plan. One app failing doesn't stop the others. Each app's moves
    /// are a signpost interval (`ax` category), closed with how many windows
    /// landed, so a recording shows which app was slow to move.
    @AXActor
    func apply(_ plan: LayoutPlan) -> ApplyReport {
        let batches = PlacementBatches(plan: plan, owners: WindowServer.windowOwners(), excluding: ownPID)
        var report = ApplyReport()
        report.record(batches.unowned, as: .failed(.windowGone))
        report.record(batches.refused, as: .failed(.notMovable))
        for batch in batches.batches {
            let placed = signposter.withInterval(
                "Move windows", "pid \(batch.pid), \(batch.placements.count) windows"
            ) {
                place(batch)
            } summary: {
                "\($0.actualFrames.count) of \(batch.placements.count) placed"
            }
            report.outcomes.merge(placed.outcomes, uniquingKeysWith: { _, latest in latest })
        }
        return report
    }

    /// Moves one app's windows, with `AXEnhancedUserInterface` suspended for
    /// the whole batch rather than toggled per window, and reports how each
    /// one went.
    @AXActor
    private func place(_ batch: PlacementBatches.Batch) -> ApplyReport {
        let owner = AXElement.application(pid: batch.pid)
        let windows: [WindowID: AXElement]
        do {
            windows = try windowsByID(of: owner)
        } catch {
            log.info("Couldn't read the windows of pid \(batch.pid): \(error, privacy: .public)")
            return ApplyReport(failing: LayoutPlan(batch.placements), with: error.moveFailure)
        }
        let outcomes = owner.withEnhancedUserInterfaceSuspended {
            WindowMove.move(batch.placements, resolvedIn: windows)
        }
        return ApplyReport(outcomes: outcomes)
    }

    /// The app's windows, keyed by window number.
    ///
    /// Elements without a number are left out: a plan can't name them.
    /// Only failures that rule out the whole app are thrown.
    @AXActor
    private func windowsByID(of owner: AXElement) throws(AXFailure) -> [WindowID: AXElement] {
        var windows: [WindowID: AXElement] = [:]
        for element in try owner.value(of: .windows) ?? [] {
            do {
                windows[try element.windowID()] = element
            } catch {
                guard error.scope != .application else { throw error }
            }
        }
        return windows
    }
}
