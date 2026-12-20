import CoreGraphics
import RutaCore

/// What Ruta read from the system for one tile command, all at the same moment.
struct WindowContext: Sendable {
    /// The frontmost regular app, if any.
    var frontmostApp: RunningApplication?
    /// The frontmost app's focused window, if Ruta may move it.
    var focusedWindow: WindowSnapshot?
    /// Eligible windows on the current Space, front to back in stacking order.
    var eligibleWindows: [WindowSnapshot]
    /// The connected displays.
    var layout: ScreenLayout
}

/// The windows a tile command arranges, and where.
struct TileTarget: Hashable, Sendable {
    /// The windows to tile, all on ``display``.
    let windows: [WindowSnapshot]
    /// The display they're tiled on. Its orientation, not the shape of
    /// ``area``, decides the grid's limits.
    let display: Display
    /// The area of ``display`` they share: its visible frame minus the
    /// screen-edge gaps.
    let area: CGRect
    /// Bundle identifiers in the order their windows should fill the grid
    /// (``GridPlanner/plan(windows:in:orientation:variant:appOrder:)``).
    let appOrder: [String]
}

/// Turns a ``TileScope`` into the windows to tile and the area to tile them in.
///
/// Pure and synchronous: ``CommandDispatcher`` reads the system first and
/// passes everything in, so every rule here is tested without fakes.
///
/// ## Rules
/// - **Scope.** ``TileScope/frontmostApp`` takes the frontmost app's windows
///   and ``TileScope/allVisible`` takes all. ``TileScope/group(_:)`` takes the
///   windows of the group's apps, filling the grid in the group's app order;
///   an unknown group has nothing to tile. ``TileScope/apps(bundleIDs:)`` does
///   the same for apps picked on the fly, in the order given.
///   ``TileScope/marked`` takes the marked windows that are still eligible,
///   filling the grid app by app in the order the apps were first marked.
/// - **Ignored apps.** Windows of apps in ``RutaConfig/ignoredBundleIDs`` are
///   always left out, whatever the scope says. Tiling the frontmost app when
///   that app is ignored reports ``NothingToDoReason/ignoredApp(_:)``, the
///   same as snapping one of its windows, because the command is about that
///   one app.
/// - **Target display.** ``TargetDisplayRule``, which the app picker shares:
///   the focused window's display, even when the focused window itself isn't
///   in the scope, or without one, the display of the frontmost window in the
///   scope. Only the scope's windows on that display are tiled. (Falling back
///   further, to the primary display, would change nothing: with no window in
///   the scope there is nothing to tile on any display.)
/// - **Area.** The target display's visible frame minus the screen-edge gaps
///   (``Display/usableFrame(gaps:)``).
struct ScopeResolver {
    /// Supplies the groups, the ignored apps and the gaps.
    let config: RutaConfig

    /// The windows `scope` covers in `context`, and where to tile them.
    ///
    /// - Parameter marked: The marked windows, in the order they were marked.
    /// - Throws: Why there's nothing to tile.
    func resolve(
        _ scope: TileScope, in context: WindowContext, marked: [WindowID]
    ) throws(NothingToDoReason)
        -> TileTarget
    {
        let (candidates, appOrder) = try members(of: scope, in: context, marked: marked)
        let ignored = Set(config.ignoredBundleIDs)
        let inScope = candidates.filter { window in
            window.app.bundleID.map { !ignored.contains($0) } ?? true
        }

        guard !context.layout.displays.isEmpty else { throw .noDisplays }
        let rule = TargetDisplayRule(layout: context.layout, focusedWindowFrame: context.focusedWindow?.frame)
        guard let display = rule.targetDisplay(for: Self.stackingOrder(of: inScope, in: context)) else {
            throw .noWindowsInScope
        }
        let windows = rule.windows(inScope, on: display)
        guard !windows.isEmpty else { throw .noWindowsInScope }

        let area = display.usableFrame(gaps: config.gaps.validated())
        guard !area.isEmpty else { throw .noUsableArea }
        return TileTarget(windows: windows, display: display, area: area, appOrder: appOrder)
    }

    /// The windows `scope` names, before the ignored-app and display filters,
    /// with the app order they fill the grid in.
    private func members(
        of scope: TileScope, in context: WindowContext, marked: [WindowID]
    )
        throws(NothingToDoReason) -> (windows: [WindowSnapshot], appOrder: [String])
    {
        let eligible = context.eligibleWindows
        switch scope {
        case .frontmostApp:
            guard let app = context.frontmostApp else { throw .noFrontmostApp }
            if let bundleID = app.bundleID, config.ignoredBundleIDs.contains(bundleID) {
                throw .ignoredApp(bundleID)
            }
            return (eligible.filter { $0.app.pid == app.pid }, [])
        case .allVisible:
            return (eligible, [])
        case .group(let id):
            guard let group = group(withID: id) else { throw .unknownGroup(id) }
            let bundleIDs = group.apps.map(\.bundleID)
            return (windows(of: bundleIDs, in: eligible), bundleIDs)
        case .apps(let bundleIDs):
            return (windows(of: bundleIDs, in: eligible), bundleIDs)
        case .marked:
            guard !marked.isEmpty else { throw .noMarkedWindows }
            let eligibleByID = Dictionary(eligible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let windows = marked.compactMap { eligibleByID[$0] }
            return (windows, Self.firstAppearances(of: windows.compactMap(\.app.bundleID)))
        }
    }

    /// The apps `scope` names by bundle identifier: a group's apps, or the
    /// apps picked on the fly. ``CommandDispatcher`` reads only those apps'
    /// windows, so an unrelated app that's slow to answer Accessibility
    /// doesn't hold up the command.
    ///
    /// - Returns: Nil for the scopes that don't name their apps (the
    ///   frontmost app, everything, marked windows), and for a group that no
    ///   longer exists.
    func namedApps(of scope: TileScope) -> [String]? {
        switch scope {
        case .group(let id): group(withID: id)?.apps.map(\.bundleID)
        case .apps(let bundleIDs): bundleIDs
        case .frontmostApp, .allVisible, .marked: nil
        }
    }

    /// The saved group with `id`, if it still exists.
    private func group(withID id: AppGroup.ID) -> AppGroup? {
        config.groups.first { $0.id == id }
    }

    /// The windows in `eligible` whose app is one of `bundleIDs`.
    private func windows(of bundleIDs: [String], in eligible: [WindowSnapshot]) -> [WindowSnapshot] {
        let wanted = Set(bundleIDs)
        return eligible.filter { window in
            window.app.bundleID.map(wanted.contains) ?? false
        }
    }

    /// `windows` front to back, as ``TargetDisplayRule`` wants them.
    ///
    /// They're looked up in the eligible windows, which are in stacking
    /// order, because marked windows come in mark order.
    private static func stackingOrder(of windows: [WindowSnapshot], in context: WindowContext) -> [WindowSnapshot] {
        let ids = Set(windows.map(\.id))
        return context.eligibleWindows.filter { ids.contains($0.id) }
    }

    /// `bundleIDs` without repeats, each where it first appears.
    private static func firstAppearances(of bundleIDs: [String]) -> [String] {
        var seen = Set<String>()
        return bundleIDs.filter { seen.insert($0).inserted }
    }
}
