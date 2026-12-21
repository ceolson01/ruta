import CoreGraphics
import RutaCore
import os

private let signposter = OSSignposter.ruta(.ax)

/// One window as the window server (Quartz) lists it.
///
/// Quartz knows facts Accessibility doesn't: which windows are drawn on the
/// current Space, their stacking order, and which process owns a window
/// number.
///
/// ## What Ruta reads from it
/// From the window list (`CGWindowListCopyWindowInfo`), Ruta reads these
/// keys of a window and no others:
/// - its number, owner and layer, here, for every window it lists;
/// - its bounds, only for drag-to-snap's hit test on the window a press
///   lands on (`WindowHit(windowInfo:excludingOwner:)`, in
///   WindowServerHitTest.swift), and in onboarding, to stand beside System
///   Settings' window.
///
/// Never a name: not the window's, which Quartz redacts without Screen
/// Recording permission, nor its app's. Keep this list true when reading
/// another key: it's part of the privacy promise in CLAUDE.md.
struct WindowServerEntry: Hashable, Sendable {
    let id: WindowID
    let ownerPID: ProcessID
    /// The window's level. 0 is the layer ordinary app windows live on;
    /// the Dock, menu bar, and "always on top" panels sit above it.
    let layer: Int
}

extension WindowServerEntry {
    /// Parses one dictionary from `CGWindowListCopyWindowInfo`. Returns nil
    /// when a key Ruta needs is missing or out of range.
    init?(windowInfo: [String: Any]) {
        guard
            let number = windowInfo[kCGWindowNumber as String] as? Int,
            let rawID = UInt32(exactly: number),
            let owner = windowInfo[kCGWindowOwnerPID as String] as? Int,
            let ownerPID = ProcessID(exactly: owner),
            let layer = windowInfo[kCGWindowLayer as String] as? Int
        else { return nil }
        self.init(id: WindowID(rawValue: rawID), ownerPID: ownerPID, layer: layer)
    }

    /// Parses the result of `CGWindowListCopyWindowInfo`, keeping its order
    /// and skipping malformed entries.
    static func entries(fromWindowInfo info: [[String: Any]]) -> [WindowServerEntry] {
        info.compactMap(WindowServerEntry.init(windowInfo:))
    }
}

/// The app windows the window server is drawing right now, front to back.
///
/// "On screen" in Quartz's sense means visible on the *current* Space. That
/// is the only reliable way to tell which Space a window is on: Accessibility
/// lists an app's windows on every Space without saying which. Minimized
/// windows and the windows of hidden apps aren't on screen either.
struct OnScreenWindows: Sendable {
    /// Each window's position in the stack, 0 for the frontmost.
    private let stackingIndexes: [WindowID: Int]

    /// - Parameter ids: Window numbers, frontmost first.
    init(frontToBack ids: [WindowID]) {
        // A window number appears once in a real list; keep the frontmost
        // position if a malformed list repeats one.
        stackingIndexes = Dictionary(
            ids.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    /// Keeps the entries on the ordinary window layer (0), in their order.
    init(entries: [WindowServerEntry]) {
        self.init(frontToBack: entries.filter { $0.layer == 0 }.map(\.id))
    }

    /// Whether the window is drawn on the current Space.
    func contains(_ id: WindowID) -> Bool {
        stackingIndexes[id] != nil
    }

    /// The window's position in the stack, 0 for the frontmost window. Nil
    /// if it isn't on screen.
    func stackingIndex(of id: WindowID) -> Int? {
        stackingIndexes[id]
    }
}

/// Reads the window server's window list.
///
/// These calls are quick, local requests to the window server, not messages
/// to other apps, and are safe on any thread. Ruta makes them on the AX actor
/// alongside the Accessibility reads they go with, so they don't block the
/// main thread either.
enum WindowServer {
    /// The ordinary app windows on the current Space, front to back.
    ///
    /// `.excludeDesktopElements` drops the desktop picture and Finder's
    /// desktop icons, which are never layout targets.
    static func onScreenWindows() -> OnScreenWindows {
        OnScreenWindows(entries: entries(options: [.optionOnScreenOnly, .excludeDesktopElements]))
    }

    /// The owning process of every window the window server knows about, on
    /// every Space.
    ///
    /// Plans only name windows by number. This tells Ruta which apps to ask
    /// for those windows, so it never talks to apps a plan doesn't involve.
    static func windowOwners() -> [WindowID: ProcessID] {
        entries(options: .optionAll).owners
    }

    /// The window server's list, read as a signpost interval (`ax`
    /// category): quick, but asked on every read and move, and its cost
    /// grows with the number of windows open.
    private static func entries(options: CGWindowListOption) -> [WindowServerEntry] {
        let which = options.contains(.optionOnScreenOnly) ? "on screen" : "every Space"
        return signposter.withInterval("Window server list", which) {
            let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
            return WindowServerEntry.entries(fromWindowInfo: info)
        } summary: {
            "\($0.count) windows"
        }
    }
}

extension [WindowServerEntry] {
    /// Each window's owning process.
    var owners: [WindowID: ProcessID] {
        Dictionary(map { ($0.id, $0.ownerPID) }, uniquingKeysWith: { first, _ in first })
    }
}
