import RutaCore

/// One row of the app picker: a running app with at least one window Ruta
/// can tile.
///
/// A plain value with no AppKit in it, so the picker's rules
/// (``AppPickerModel``) don't depend on the UI. The view finds the icon
/// from ``bundleID`` (``AppIconCache``).
nonisolated struct PickableApp: Hashable, Identifiable, Sendable {
    /// What ``TileScope/apps(bundleIDs:)`` matches windows by, so it's also
    /// the row's identity.
    let bundleID: String
    /// The app's localized name, which the filter matches.
    let name: String
    /// How many of the app's windows Ruta can tile right now, across all
    /// displays on the current Space.
    let windowCount: Int

    var id: String { bundleID }
}

extension PickableApp {
    /// The apps that own `windows`, one row per app, in the order of each
    /// app's frontmost window.
    ///
    /// - Order: `windows` come front to back, as
    ///   ``WindowProviding/eligibleWindows(ownedBy:)`` returns them, so the
    ///   first row is the app whose window is in front, usually the app the
    ///   user was just in. That's the app switcher's order too, and it puts
    ///   the likeliest choice under the initial highlight.
    /// - Grouping: by bundle identifier rather than by process, because the
    ///   tile command matches windows by bundle identifier. Two processes of
    ///   one app would be tiled together, so they're one row.
    /// - Apps without a bundle identifier are left out:
    ///   ``TileScope/apps(bundleIDs:)`` has no way to name them.
    /// - Apps in `ignored` are left out: Ruta never moves their windows, so
    ///   picking one would tile nothing.
    static func apps(owning windows: [WindowSnapshot], ignoring ignored: Set<String>) -> [PickableApp] {
        var firstSeen: [(bundleID: String, name: String)] = []
        var counts: [String: Int] = [:]
        for window in windows {
            guard let bundleID = window.app.bundleID, !ignored.contains(bundleID) else { continue }
            if counts[bundleID] == nil {
                firstSeen.append((bundleID, window.app.name))
            }
            counts[bundleID, default: 0] += 1
        }
        return firstSeen.map { app in
            PickableApp(bundleID: app.bundleID, name: app.name, windowCount: counts[app.bundleID, default: 0])
        }
    }
}
