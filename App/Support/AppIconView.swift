import AppKit
import SwiftUI

/// An app's icon at a fixed size, for a row in a list of apps.
///
/// Takes the image rather than looking it up, so the lookup stays out of
/// `body`: get it from the list's ``AppIconProvider``. Hidden from
/// VoiceOver because the app's name is always next to it.
struct AppIconView: View {
    /// The icon, from ``AppIconProvider/icon(forBundleID:)``.
    let icon: NSImage
    /// The edge length in points.
    var size: CGFloat = 24

    var body: some View {
        Image(nsImage: icon)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
