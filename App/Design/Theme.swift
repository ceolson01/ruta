import AppKit
import SwiftUI

/// Ruta's design tokens: a calm, Scandinavian palette with one accent colour,
/// a small spacing scale and a few type styles.
///
/// Views read tokens from here instead of hard-coding values, so the look can
/// change in one place.
enum Theme {
    // MARK: Colours

    /// Page background: snow in light mode, night in dark mode.
    static let background = Color.adaptive(light: 0xF7F5F0, dark: 0x1C1E21)
    /// Cards and grouped surfaces: birch in light mode, slate in dark mode.
    static let surface = Color.adaptive(light: 0xE8E2D6, dark: 0x2A2D31)
    /// The single accent: fjord blue. Use it for interactive and selected things only.
    static let accent = Color.adaptive(light: 0x5B7C99, dark: 0x86A6C2)
    /// The accent as a fill behind white text or glyphs, such as a
    /// prominent button. The same fjord blue in light mode; deeper in dark
    /// mode, where the lighter `accent` would leave white text too faint to
    /// read (about 2.5:1 against 5:1).
    static let accentFill = Color.adaptive(light: 0x5B7C99, dark: 0x4F7190)
    /// A quiet secondary accent for success and "granted" states.
    static let secondaryAccent = Color.adaptive(light: 0x8FA89A, dark: 0x9DB5A8)
    /// Swedish ochre, for something that needs another look, such as a
    /// permission change that missed Ruta. Not an error colour: nothing is
    /// broken, the user just has a step to redo. Dark enough for a white
    /// glyph on it, and for it to stand out on the background, in both
    /// modes (3:1 or better, the minimum for icons).
    static let caution = Color.adaptive(light: 0xA8792A, dark: 0x9C6F26)
    /// Primary text: charcoal in light mode, linen in dark mode.
    static let text = Color.adaptive(light: 0x2E2E2E, dark: 0xECE8E1)

    // MARK: Spacing

    /// The spacing scale, in points. Compose layouts from these steps only.
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
    }

    // MARK: Shape

    /// Corner radii, in points.
    enum Radius {
        static let standard: CGFloat = 10
        static let small: CGFloat = 6
    }

    // MARK: Typography

    /// Type styles. Rounded design gives Ruta a soft, friendly voice.
    enum Typography {
        static let title = Font.system(.title, design: .rounded, weight: .semibold)
        static let headline = Font.system(.headline, design: .rounded)
        static let body = Font.system(.body)
        static let caption = Font.system(.caption)
        static let monospacedCaption = Font.system(.caption, design: .monospaced)
    }

    /// The fixed width of the Settings window's content.
    static let settingsWidth: CGFloat = 560
}

extension Color {
    /// A colour that switches between two 24-bit RGB values with the
    /// system appearance.
    ///
    /// It goes through `NSColor`'s dynamic provider so the value follows light
    /// and dark mode without the view having to read the colour scheme.
    fileprivate static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor(rgb: isDark ? dark : light)
            })
    }
}

extension NSColor {
    /// An sRGB colour from a 24-bit `0xRRGGBB` value.
    fileprivate convenience init(rgb: UInt32) {
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1)
    }
}
