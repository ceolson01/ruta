import CoreGraphics
import RutaCore

/// The rules for a window dropped on a snap zone: which windows a drop may
/// snap, and the frame one gets.
///
/// ## Why one home
/// Two places need these rules. Drag-to-snap (``DragToSnap``) follows them
/// to decide whether a drag is one it should follow at all, and to work out
/// where the preview goes. The dispatcher
/// (``CommandDispatcher/submit(_:)-(WindowSnapRequest)``) follows them to
/// carry out the drop. If each kept its own copy, the copies could drift
/// apart, and the preview would promise a snap the drop then refuses, or
/// show a frame the window doesn't get. With one copy here they can't.
///
/// ## Fresh each time
/// Made from the config as it is at that moment, like ``ScopeResolver``.
/// Make a new one whenever the rules are needed, so a change in Settings
/// applies from then on.
struct SnapDropRules {
    /// The size a drop always gives: the first (½ for a half). Dropping a
    /// window is a new placement, not a repeat press, so it never cycles.
    static let variant = 0

    /// Plans the frame, with the config's gaps and snap options.
    let planner: SnapPlanner
    /// The apps whose windows Ruta leaves alone.
    private let ignoredBundleIDs: Set<String>

    /// The rules as `config` sets them.
    init(config: RutaConfig) {
        planner = SnapPlanner(gaps: config.gaps, options: config.snap)
        ignoredBundleIDs = Set(config.ignoredBundleIDs)
    }

    /// The window `id` of `owner`, read fresh, if a drop may snap it.
    ///
    /// A drop may snap a window that's eligible for layout (a standard
    /// window on the current Space, not minimized or full screen: see
    /// ``WindowProviding/eligibleWindows(ownedBy:)``) and isn't an ignored
    /// app's. Only `owner`'s windows are read, so a busy app elsewhere can't
    /// hold up a drag.
    ///
    /// - Throws: ``SnapDropRefusal``, saying why the window may not be
    ///   snapped.
    func window(
        _ id: WindowID, ownedBy owner: ProcessID, from windows: any WindowProviding
    ) async throws(SnapDropRefusal) -> WindowSnapshot {
        let appWindows: [WindowSnapshot]
        do {
            appWindows = try await windows.eligibleWindows(ownedBy: [owner])
        } catch {
            throw .unreadable(error)
        }
        // An app that refuses Ruta's requests is left out of the read, like
        // one that doesn't answer, so its window counts as gone too.
        guard let window = appWindows.first(where: { $0.id == id }) else { throw .windowGone }
        if let bundleID = window.app.bundleID, ignoredBundleIDs.contains(bundleID) {
            throw .ignoredApp(bundleID)
        }
        return window
    }

    /// The frame a window at `window` gets when it's dropped for `action` on
    /// `display`. Nil when the action doesn't apply there: screen-edge gaps
    /// that leave no usable area, say.
    ///
    /// Planned on `display` alone, whichever display the window overlaps
    /// most (``SnapPlanner/frame(for:variant:window:on:)``): a dropped window
    /// belongs on the display under the pointer.
    ///
    /// The zone actions (halves, quarters, maximize) each fill a set part of
    /// the display, wherever the window is. So the preview, worked out from
    /// the frame read as the drag began, and the drop, worked out from the
    /// frame where the window was let go, get the same frame.
    func frame(for action: SnapAction, window: CGRect, on display: Display) -> CGRect? {
        planner.frame(for: action, variant: Self.variant, window: window, on: display)
    }
}

/// Why a drop may not snap a window.
enum SnapDropRefusal: Error, Hashable {
    /// No window could be read: Ruta has no Accessibility access at all.
    case unreadable(WindowQueryError)
    /// The window closed, or isn't one Ruta may move: not a standard window,
    /// minimized, full screen, on another Space, or its app refuses Ruta's
    /// requests.
    case windowGone
    /// The window's app is one the user told Ruta to leave alone. Holds its
    /// bundle identifier.
    case ignoredApp(String)
}
