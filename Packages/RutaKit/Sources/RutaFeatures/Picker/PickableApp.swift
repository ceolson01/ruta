import RutaCore

/// One row of the app picker: a running app with at least one window that
/// tiling it would move.
///
/// A plain value, so the picker's rules (``AppPickerModel``) don't depend
/// on the UI. The app finds the icon from ``bundleID``.
public struct PickableApp: Hashable, Identifiable, Sendable {
    /// What ``TileScope/apps(bundleIDs:)`` matches windows by, so it's also
    /// the row's identity.
    public let bundleID: String
    /// The app's localized name, which the filter matches.
    public let name: String
    /// How many of the app's windows tiling it would move: its eligible
    /// windows on the target display (see ``apps(owning:ignoring:on:)``).
    public let windowCount: Int

    /// The row's identity: the bundle identifier.
    public var id: String { bundleID }

    /// A row for the app with `bundleID`.
    public init(bundleID: String, name: String, windowCount: Int) {
        self.bundleID = bundleID
        self.name = name
        self.windowCount = windowCount
    }
}

extension PickableApp {
    /// The apps to offer, one row per app, counting only the windows that
    /// tiling them would move.
    ///
    /// - Display: the picker shows only the target display's windows, as
    ///   `rule` picks it for every window on offer. With a focused window,
    ///   that's the focused window's display whatever the user picks. Without
    ///   one, tiling falls back to the display of the frontmost *picked*
    ///   window, so an app is offered only when its own frontmost window is
    ///   on the target display. Then whichever apps the user picks, the
    ///   frontmost of their windows is on that display too, and tiling them
    ///   moves exactly the windows the rows count.
    /// - Order: `windows` come front to back, as
    ///   ``WindowProviding/eligibleWindows(ownedBy:)`` returns them, and the
    ///   rows follow each app's frontmost window on the display. So the first
    ///   row is usually the app the user was just in: that's the app
    ///   switcher's order too, and it puts the likeliest choice under the
    ///   initial highlight.
    /// - Grouping: by bundle identifier rather than by process, because the
    ///   tile command matches windows by bundle identifier. Two processes of
    ///   one app would be tiled together, so they're one row.
    /// - Apps without a bundle identifier are left out:
    ///   ``TileScope/apps(bundleIDs:)`` has no way to name them.
    /// - Apps in `ignored` are left out: Ruta never moves their windows, so
    ///   picking one would tile nothing.
    ///
    /// - Parameters:
    ///   - windows: Every eligible window on the current Space, front to
    ///     back.
    ///   - ignored: The bundle identifiers of the apps Ruta leaves alone.
    ///   - rule: The displays and the focused window, read when the picker
    ///     opened.
    public static func apps(
        owning windows: [WindowSnapshot], ignoring ignored: Set<String>, on rule: TargetDisplayRule
    ) -> [PickableApp] {
        let offered = offered(windows, ignoring: ignored)
        guard let display = rule.targetDisplay(for: offered) else { return [] }

        var rows: [PickableApp] = []
        var seen = Set<String>()
        for window in rule.windows(offered, on: display) {
            guard let bundleID = window.app.bundleID, seen.insert(bundleID).inserted else { continue }
            let appWindows = offered.filter { $0.app.bundleID == bundleID }
            // Tiling this app alone must land on `display` too.
            guard rule.targetDisplay(for: appWindows)?.id == display.id else { continue }
            let windowCount = rule.windows(appWindows, on: display).count
            rows.append(PickableApp(bundleID: bundleID, name: window.app.name, windowCount: windowCount))
        }
        return rows
    }

    /// The windows the picker may offer: those of apps with a bundle
    /// identifier (tiling names apps by it) that the user doesn't ignore.
    /// Their target display is where the picker belongs.
    public static func offered(_ windows: [WindowSnapshot], ignoring ignored: Set<String>) -> [WindowSnapshot] {
        windows.filter { window in
            window.app.bundleID.map { !ignored.contains($0) } ?? false
        }
    }
}
