import AppKit
import UniformTypeIdentifiers

/// App icons by bundle identifier, each looked up once.
///
/// Rows redraw whenever the highlight or the filter changes, and finding an
/// icon asks Launch Services where the app is installed. The picker keeps one
/// cache for as long as it's open, so each icon is found once, and an app
/// that changed its icon shows the new one the next time the picker opens.
///
/// A plain class rather than observable state: filling the cache changes
/// nothing on screen, so views mustn't redraw because of it.
final class AppIconCache {
    private var icons: [String: NSImage] = [:]

    /// The icon of the app with `bundleID`, or the generic app icon when
    /// Launch Services doesn't know the app.
    func icon(forBundleID bundleID: String) -> NSImage {
        if let icon = icons[bundleID] {
            return icon
        }
        let workspace = NSWorkspace.shared
        let icon =
            workspace.urlForApplication(withBundleIdentifier: bundleID).map { workspace.icon(forFile: $0.path) }
            ?? workspace.icon(for: .application)
        icons[bundleID] = icon
        return icon
    }
}
