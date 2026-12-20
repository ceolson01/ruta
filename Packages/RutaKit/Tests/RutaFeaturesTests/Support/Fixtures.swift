import CoreGraphics
import RutaCore
import Testing

/// Apps, displays and windows shared by the RutaFeatures tests.
nonisolated enum Fixtures {
    static let terminal = RunningApplication(pid: 101, bundleID: "com.apple.Terminal", name: "Terminal")
    static let chrome = RunningApplication(pid: 202, bundleID: "com.google.Chrome", name: "Chrome")
    static let notes = RunningApplication(pid: 303, bundleID: "com.apple.Notes", name: "Notes")

    /// A 1920×1080 primary display with a 25-point menu bar.
    static let mainDisplay = Display(
        id: DisplayID(rawValue: 1), name: "Main",
        frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 25, width: 1920, height: 1055),
        isPrimary: true)

    /// A second 1920×1080 display to the right of the main one.
    static let sideDisplay = Display(
        id: DisplayID(rawValue: 2), name: "Side",
        frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
        isPrimary: false)

    /// The main display's usable area with the default gaps: where the
    /// dispatcher tiles and snaps with the default config.
    static let mainArea = mainDisplay.usableFrame(gaps: GapOptions())

    /// A window snapshot, for the pure tests.
    static func snapshot(
        _ id: UInt32, _ app: RunningApplication = terminal, at frame: CGRect? = nil, focused: Bool = false
    ) -> WindowSnapshot {
        WindowSnapshot(
            id: WindowID(rawValue: id), app: app, title: "\(app.name) \(id)",
            frame: frame ?? cascadeFrame(id, on: mainDisplay), isFocused: focused)
    }

    /// `count` windows of `app` with IDs from `firstID`, cascaded on `display`.
    static func cascade(
        _ count: Int, of app: RunningApplication = terminal, from firstID: UInt32 = 1, on display: Display = mainDisplay
    ) -> [FakeDesktop.Window] {
        (0..<UInt32(count)).map { offset in
            FakeDesktop.Window(firstID + offset, app, at: cascadeFrame(firstID + offset, on: display))
        }
    }

    /// A 700×500 frame a little down and right of the previous ID's, so
    /// every window has its own place on `display`.
    static func cascadeFrame(_ id: UInt32, on display: Display) -> CGRect {
        let offset = CGFloat(id % 20) * 24
        return CGRect(x: display.frame.minX + 60 + offset, y: display.frame.minY + 80 + offset, width: 700, height: 500)
    }
}
