import RutaCore
import os

private let log = Logger.ruta(.ax)

/// Applies layout plans through Accessibility.
///
/// A plan names windows only by number, so the mover first finds each
/// window's app (``WindowServer/windowOwners()``), then asks each involved
/// app for its windows and matches them by number. That lookup is local to
/// one ``apply(_:)`` call and never cached: a cached element can point to a
/// window that has since closed, and Accessibility is the source of truth.
struct AXWindowMover: Sendable {
    /// How long one Accessibility call may wait for an app.
    /// See ``AXElement/windowOwner(pid:messagingTimeout:)``.
    let messagingTimeout: Float
    /// Ruta's own process, whose windows are never moved.
    let ownPID: ProcessID

    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// Apps are handled one after another, in the order they first appear in
    /// the plan. One app failing doesn't stop the others.
    @AXActor
    func apply(_ plan: LayoutPlan) -> ApplyReport {
        let batches = PlacementBatches(plan: plan, owners: WindowServer.windowOwners(), excluding: ownPID)
        var report = ApplyReport()
        report.record(batches.unowned, as: .failed(.windowGone))
        report.record(batches.refused, as: .failed(.notMovable))
        for batch in batches.batches {
            place(batch, into: &report)
        }
        return report
    }

    /// Moves one app's windows, with `AXEnhancedUserInterface` suspended for
    /// the whole batch rather than toggled per window.
    @AXActor
    private func place(_ batch: PlacementBatches.Batch, into report: inout ApplyReport) {
        let owner: AXElement
        let windows: [WindowID: AXElement]
        do {
            owner = try AXElement.windowOwner(pid: batch.pid, messagingTimeout: messagingTimeout)
            windows = try windowsByID(of: owner)
        } catch {
            log.info("Couldn't read the windows of pid \(batch.pid): \(String(describing: error), privacy: .public)")
            report.record(batch.placements, as: .failed(error.moveFailure))
            return
        }
        let outcomes = owner.withEnhancedUserInterfaceSuspended {
            WindowMove.move(batch.placements, resolvedIn: windows)
        }
        report.outcomes.merge(outcomes, uniquingKeysWith: { _, latest in latest })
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
