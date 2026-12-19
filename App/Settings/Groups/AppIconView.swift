import AppKit
import SwiftUI

/// An app's icon, fetched from its bundle.
struct AppIconView: View {
    /// The app bundle, or nil when the app can't be found.
    let url: URL?
    /// The edge length in points.
    var size: CGFloat = 24

    /// The icon of the installed app with `bundleID`, or the generic one when
    /// that app isn't installed any more (a group keeps apps it can't find).
    init(bundleID: String, size: CGFloat = 24) {
        self.url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        self.size = size
    }

    /// The icon of the app at `url`.
    init(url: URL, size: CGFloat = 24) {
        self.url = url
        self.size = size
    }

    var body: some View {
        // An empty path makes NSWorkspace return its generic document icon.
        Image(nsImage: NSWorkspace.shared.icon(forFile: url?.path(percentEncoded: false) ?? ""))
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
