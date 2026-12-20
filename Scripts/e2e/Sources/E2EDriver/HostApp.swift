import AppKit
import Foundation

/// The window host (`Scripts/e2e/WindowHost`), launched as a child process and
/// spoken to over stdin and stdout.
actor HostApp {
    /// The first host's bundle ID: the one the single-app scenarios tile.
    static let firstBundleID = "com.curtisolson.ruta-e2e-host"
    /// The second host: the same program in a second bundle (`run.sh` makes
    /// it), so Ruta sees two apps. That's how the cross-app scenario mixes
    /// apps without moving a window of the user's.
    static let secondBundleID = "com.curtisolson.ruta-e2e-host2"

    /// The bundle ID this host's app runs under.
    let bundleID: String
    /// What its windows' titles start with, before the number.
    let titlePrefix: String

    private let appURL: URL
    private let process = Process()
    private let input = Pipe()
    private let lines: AsyncStream<String>
    private let exits: AsyncStream<Void>

    var processIdentifier: pid_t { process.processIdentifier }

    /// Starts the host app at `appURL` with `windowCount` windows. It reports
    /// on stdout when they're on screen: see ``waitUntilReady(windowCount:)``.
    init(appURL: URL, bundleID: String = HostApp.firstBundleID, titlePrefix: String = "E2E", windowCount: Int) throws {
        self.appURL = appURL
        self.bundleID = bundleID
        self.titlePrefix = titlePrefix
        let output = Pipe()
        process.executableURL = appURL.appending(path: "Contents/MacOS/WindowHost")
        process.arguments = [String(windowCount), titlePrefix]
        process.standardInput = input
        process.standardOutput = output

        let (exitStream, exitContinuation) = AsyncStream.makeStream(of: Void.self)
        process.terminationHandler = { _ in
            exitContinuation.yield()
            exitContinuation.finish()
        }
        let (lineStream, lineContinuation) = AsyncStream.makeStream(of: String.self)
        let reader = output.fileHandleForReading
        Task {
            // Ends when the host exits and closes its end of the pipe.
            do {
                for try await line in reader.bytes.lines { lineContinuation.yield(line) }
            } catch {}
            lineContinuation.finish()
        }
        lines = lineStream
        exits = exitStream
        try process.run()
    }

    /// Suspends until the host reports its windows are on screen.
    func waitUntilReady(windowCount: Int) async throws {
        try await waitForLine("ready \(windowCount)", timeout: 15)
    }

    /// Closes the window titled `title`, and suspends until the host says it did.
    func closeWindow(number: Int) async throws {
        let title = "\(titlePrefix) \(number)"
        try send("close \(title)")
        try await waitForLine("closed \(title)", timeout: 10)
    }

    /// Brings the host to the front and suspends until macOS says it's there.
    ///
    /// The host asks for focus itself, but an app started from a terminal
    /// can't always take it, so this asks the system as well (the same request
    /// as clicking its Dock icon).
    ///
    /// The listener goes in *before* the request. Activation can land before
    /// `openApplication` returns, and a notification posted while nobody
    /// listens is gone for good, which would turn a fast success into a
    /// five-second timeout.
    func activate() async throws {
        guard !isFrontmost else { return }
        let pid = process.processIdentifier
        let (activations, continuation) = AsyncStream.makeStream(of: pid_t.self)
        let center = NSWorkspace.shared.notificationCenter
        // `addObserver` registers at once, unlike an async sequence of
        // notifications, which may only start listening when first iterated.
        let observer = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let activated = app?.processIdentifier { continuation.yield(activated) }
        }
        defer {
            center.removeObserver(observer)
            continuation.finish()
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        do {
            try await withDeadline(5, waitingFor: "the host to come to the front") {
                for await activated in activations where activated == pid { return }
            }
        } catch {
            // The activation may have been announced before the host was the
            // process the system meant; ask what's in front now.
            guard isFrontmost else {
                let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "another app"
                throw E2EError("The host couldn't take focus; \(front) is still in front.")
            }
        }
    }

    /// Quits the host and suspends until it's gone. Safe to call twice, and
    /// after the host has died.
    func quit() async {
        guard process.isRunning else { return }
        try? send("quit")
        do {
            try await withDeadline(5, waitingFor: "the host to quit") { [self] in
                await waitForExit()
            }
        } catch {
            process.terminate()
        }
    }

    private var isFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier
    }

    private func nextLine() async -> String? {
        for await line in lines { return line }
        return nil
    }

    private func waitForExit() async {
        for await _ in exits { return }
    }

    private func send(_ line: String) throws {
        try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
    }

    private func waitForLine(_ expected: String, timeout: Double) async throws {
        try await withDeadline(timeout, waitingFor: "the host to say “\(expected)”") { [self] in
            while let line = await nextLine() {
                if line == expected { return }
            }
            throw E2EError("The host quit before it said “\(expected)”.")
        }
    }
}
