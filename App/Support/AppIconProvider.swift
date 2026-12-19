import AppKit
import RutaCore
import UniformTypeIdentifiers

/// App icons by bundle identifier, and the names that come with them, each
/// app looked up once.
///
/// Ruta's lists of apps (the Groups editor, Add Apps, Ignored Apps, the
/// running-apps picker and the app picker) know apps by bundle identifier,
/// and finding an app's icon or name asks Launch Services where it's
/// installed. Views redraw often, on every keystroke in a group's name say,
/// so asking from `body` would repeat that for every row each time. A list
/// keeps one provider in its state and asks it instead: the first request
/// for an app looks it up, every later one gets the same answer.
///
/// An app Launch Services doesn't know (a group keeps apps that have since
/// been uninstalled) gets the generic application icon and no name. That
/// fallback is made here and nowhere else, so every list shows a missing app
/// the same way.
///
/// A provider lives as long as the list that keeps it, so an app that
/// changed its icon shows the new one the next time the list opens. A plain
/// class rather than observable state: filling the cache changes nothing on
/// screen, so views mustn't redraw because of it.
final class AppIconProvider {
    /// What Launch Services told us about one app.
    private struct Lookup {
        /// The app's name, or nil when it isn't installed.
        let name: String?
        let icon: NSImage
    }

    private var lookups: [String: Lookup] = [:]

    /// The icon of the app with `bundleID`, or the generic application icon
    /// when it isn't installed.
    func icon(forBundleID bundleID: String) -> NSImage {
        lookup(bundleID).icon
    }

    /// The name of the installed app with `bundleID`, named the way
    /// ``InstalledApps`` names the apps it finds, or nil when it isn't
    /// installed.
    ///
    /// For lists that store only bundle identifiers, such as Ignored Apps.
    /// It comes from the same lookup as the icon, so a row showing both asks
    /// Launch Services once.
    func name(forBundleID bundleID: String) -> String? {
        lookup(bundleID).name
    }

    private func lookup(_ bundleID: String) -> Lookup {
        if let known = lookups[bundleID] {
            return known
        }
        let workspace = NSWorkspace.shared
        let found =
            if let url = workspace.urlForApplication(withBundleIdentifier: bundleID) {
                Lookup(
                    name: InstalledApps.app(at: url)?.name,
                    icon: workspace.icon(forFile: url.path(percentEncoded: false)))
            } else {
                Lookup(name: nil, icon: workspace.icon(for: .application))
            }
        lookups[bundleID] = found
        return found
    }
}
