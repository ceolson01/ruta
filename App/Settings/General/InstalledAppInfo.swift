import AppKit
import UniformTypeIdentifiers

/// How an app is shown in a list: its name and icon, looked up from its
/// bundle identifier.
///
/// The config stores only bundle IDs for ignored apps, since a name can be
/// localized or change. The app may not be installed any more, so the name
/// is optional and the caller falls back to the bundle ID.
struct InstalledAppInfo {
    /// The name Finder shows, without `.app`. Nil when the app isn't installed.
    let name: String?
    /// The app's icon, or the generic application icon when it isn't installed.
    let icon: NSImage

    /// Looks up the app with `bundleID` through Launch Services.
    init(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            name = nil
            icon = NSWorkspace.shared.icon(for: .application)
            return
        }
        name = FileManager.default.displayName(atPath: url.path(percentEncoded: false))
            .replacing(/\.app$/, with: "")
        icon = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
    }
}
