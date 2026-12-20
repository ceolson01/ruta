import AppKit
import Foundation
import RutaCore

/// The apps Ruta works with and which one is frontmost, as AppKit reports
/// them at one moment.
///
/// AppKit updates `NSRunningApplication` on the main thread, so Ruta reads
/// it there (``current(excluding:)``) and copies what it needs into this
/// `Sendable` value. The value then crosses to the AX actor, where the
/// Accessibility work happens. Everything else here is pure selection logic.
struct WorkspaceSnapshot: Hashable, Sendable {
    /// The eligible apps (see ``WorkspaceApplication/isEligible(ownPID:)``),
    /// hidden or not, in AppKit's order.
    let applications: [WorkspaceApplication]
    /// The frontmost app's process, or nil when no eligible app is in front:
    /// nothing is, Ruta itself is (its Settings window), or an app that isn't
    /// regular is.
    let frontmostPID: ProcessID?

    /// - Parameters:
    ///   - applications: Every running app, eligible or not.
    ///   - ownPID: Ruta's own process. It's dropped here, at the source, so
    ///     no query can ever return or move one of Ruta's windows.
    init(applications: [WorkspaceApplication], frontmostPID: ProcessID?, excluding ownPID: ProcessID) {
        let eligible = applications.filter { $0.isEligible(ownPID: ownPID) }
        self.applications = eligible
        self.frontmostPID = eligible.contains { $0.pid == frontmostPID } ? frontmostPID : nil
    }
}

// MARK: - Selection

extension WorkspaceSnapshot {
    /// The frontmost app, if it's eligible.
    ///
    /// Nil while Ruta's own Settings window is in front: no other app's
    /// window has focus then.
    var frontmostApplication: RunningApplication? {
        applications.first { $0.pid == frontmostPID }?.runningApplication
    }

    /// Every eligible app, hidden or not, sorted by name the way Finder sorts.
    var applicationsByName: [RunningApplication] {
        applications.map(\.runningApplication).sorted(by: Self.nameOrder)
    }

    /// The eligible apps the user hid (⌘H), in AppKit's order. Their windows
    /// are never read; the debug dump lists the apps instead (see
    /// ``WindowSurvey``).
    var hiddenApplications: [RunningApplication] {
        applications.filter(\.isHidden).map(\.runningApplication)
    }

    /// The apps whose windows may be laid out: eligible and not hidden,
    /// optionally limited to `pids`, in AppKit's order.
    func layoutCandidates(limitedTo pids: Set<ProcessID>?) -> [RunningApplication] {
        applications
            .filter { !$0.isHidden && (pids?.contains($0.pid) ?? true) }
            .map(\.runningApplication)
    }

    /// Finder's name order ("App 2" before "App 10"), then process ID so two
    /// copies of the same app always come out in the same order.
    private static func nameOrder(_ lhs: RunningApplication, _ rhs: RunningApplication) -> Bool {
        switch lhs.name.localizedStandardCompare(rhs.name) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: lhs.pid < rhs.pid
        }
    }
}

// MARK: - Reading from AppKit

extension WorkspaceSnapshot {
    /// Reads the running apps from `NSWorkspace`.
    @MainActor
    static func current(excluding ownPID: ProcessID) -> WorkspaceSnapshot {
        let workspace = NSWorkspace.shared
        return WorkspaceSnapshot(
            applications: WorkspaceApplication.allRunning(in: workspace),
            frontmostPID: workspace.frontmostApplication?.processIdentifier,
            excluding: ownPID
        )
    }
}
