// A tiny app that owns some plain windows, so the end-to-end harness has
// something of its own to tile and never touches the user's apps.
//
// Usage: WindowHost [count [title prefix]]     (default 6, "E2E")
//
// It talks over stdin and stdout, one line at a time:
//
//   stdout  ready <count>       every window is on screen
//           closed <title>      a window was closed on request
//   stdin   close <title>       close the window with that title ("E2E 3")
//           quit                quit now
//
// When stdin closes, the host quits. So if the driver dies, its windows don't
// outlive it.

import AppKit

@MainActor
final class HostDelegate: NSObject, NSApplicationDelegate {
    private let windowCount: Int
    private let titlePrefix: String
    private var windows: [NSWindow] = []
    private var hasReportedReady = false

    init(windowCount: Int, titlePrefix: String) {
        self.windowCount = windowCount
        self.titlePrefix = titlePrefix
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        windows = (1...windowCount).map(makeWindow)
        // Occlusion state is how AppKit says "this window is really on
        // screen", which is what "ready" means; ordering a window front only
        // asks for it.
        for window in windows {
            NotificationCenter.default.addObserver(
                self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification,
                object: window)
        }
        // `orderFrontRegardless` puts the windows in front of other apps'
        // windows even while this app isn't active. `makeKeyAndOrderFront`
        // doesn't: from an inactive app (a host started from a terminal, which
        // macOS may refuse to activate) the windows would open behind
        // whatever is in front, perhaps fully covered, and never count as
        // visible. The driver would then wait for "ready" before it ever got
        // to ask for focus. Ordering first and activating second means
        // "ready" doesn't depend on the activation request being granted.
        for window in windows {
            window.orderFrontRegardless()
        }
        NSApp.activate()
        reportReadyIfVisible()
        listenForCommands()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func title(number: Int) -> String {
        "\(titlePrefix) \(number)"
    }

    /// A window titled "<prefix> <number>", at its own spot on the main screen, so
    /// the starting layout is scattered and differs from any tiled one.
    private func makeWindow(number: Int) -> NSWindow {
        let size = NSSize(width: 480, height: 320)
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let step = 36.0 * Double(number - 1)
        let origin = NSPoint(x: visible.minX + 80 + step, y: visible.maxY - size.height - 80 - step)
        let window = NSWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = title(number: number)
        window.isReleasedWhenClosed = false
        let label = NSTextField(labelWithString: "\(number)")
        label.font = .systemFont(ofSize: 96, weight: .thin)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: content.centerYAnchor),
        ])
        window.contentView = content
        return window
    }

    @objc private func occlusionChanged(_ notification: Notification) {
        reportReadyIfVisible()
    }

    private func reportReadyIfVisible() {
        guard !hasReportedReady, windows.allSatisfy({ $0.occlusionState.contains(.visible) }) else { return }
        hasReportedReady = true
        send("ready \(windows.count)")
    }

    private func listenForCommands() {
        Task { @MainActor in
            do {
                for try await line in FileHandle.standardInput.bytes.lines {
                    handle(line)
                }
            } catch {}
            NSApp.terminate(nil)
        }
    }

    private func handle(_ line: String) {
        if line == "quit" {
            NSApp.terminate(nil)
        } else if line.hasPrefix("close "), let window = windows.first(where: { $0.title == line.dropFirst(6) }) {
            window.close()
            send("closed \(window.title)")
        }
    }

    private func send(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}

let count = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 6
let titlePrefix = CommandLine.arguments.dropFirst(2).first ?? "E2E"
let delegate = HostDelegate(windowCount: max(1, count), titlePrefix: titlePrefix)
let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
