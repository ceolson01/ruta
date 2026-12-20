import AppKit
import Foundation

/// The window host (`Scripts/e2e/WindowHost`), launched as a child process and
/// spoken to over stdin and stdout.
actor HostApp {
    static let bundleID = "com.curtisolson.ruta-e2e-host"

    private let appURL: URL
    private let process = Process()
    private let input = Pipe()
    private let lines: AsyncStream<String>
    private let exits: AsyncStream<Void>

    var processIdentifier: pid_t { process.processIdentifier }

    /// Starts the host app at `appURL` with `windowCount` windows. It reports
    /// on stdout when they're on screen: see ``waitUntilReady(windowCount:)``.
    init(appURL: URL, windowCount: Int) throws {
        self.appURL = appURL
        let output = Pipe()
        process.executableURL = appURL.appending(path: "Contents/MacOS/WindowHost")
        process.arguments = [String(windowCount)]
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
    func closeWindow(titled title: String) async throws {
        try send("close \(title)")
        try await waitForLine("closed \(title)", timeout: 10)
    }

    /// Brings the host to the front and suspends until macOS says it's there.
    ///
    /// The host asks for focus itself, but an app started from a terminal
    /// can't always take it, so this asks the system as well (the same request
    /// as clicking its Dock icon).
    func activate() async throws {
        guard !isFrontmost else { return }
        let pid = process.processIdentifier
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        do {
            try await withDeadline(5, waitingFor: "the host to come to the front") {
                let activations = NSWorkspace.shared.notificationCenter.notifications(
                    named: NSWorkspace.didActivateApplicationNotification)
                for await note in activations {
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    if app?.processIdentifier == pid { return }
                }
            }
        } catch {
            // The activation may have landed before the wait began.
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
