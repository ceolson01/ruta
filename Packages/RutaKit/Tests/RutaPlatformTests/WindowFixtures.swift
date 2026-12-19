import CoreGraphics

@testable import RutaCore
@testable import RutaPlatform

/// Builders for the plain values the window tests use.
enum WindowFixtures {
    static let safari = RunningApplication(pid: 100, bundleID: "com.apple.Safari", name: "Safari")
    static let terminal = RunningApplication(pid: 200, bundleID: "com.apple.Terminal", name: "Terminal")
    static let notes = RunningApplication(pid: 300, bundleID: "com.apple.Notes", name: "Notes")

    static func id(_ raw: UInt32) -> WindowID { WindowID(rawValue: raw) }

    static func window(_ raw: UInt32, title: String = "", frame: CGRect = .zero) -> EligibleWindow {
        EligibleWindow(id: id(raw), title: title, frame: frame)
    }

    static func placement(_ raw: UInt32, _ frame: CGRect = CGRect(x: 0, y: 0, width: 100, height: 100)) -> Placement {
        Placement(windowID: id(raw), frame: frame)
    }
}
