import AppKit
import RutaCore
import Testing

@testable import RutaPlatform

@Suite("WorkspaceApplication")
struct WorkspaceApplicationTests {
    static let rutaPID: ProcessID = 1

    @Test("Only regular apps other than Ruta are eligible, hidden or not")
    func eligibility() {
        #expect(WorkspaceApplication.fixture(pid: 200, name: "Safari").isEligible(ownPID: Self.rutaPID))
        #expect(
            WorkspaceApplication.fixture(pid: 201, name: "Notes", isHidden: true).isEligible(ownPID: Self.rutaPID))
        #expect(
            !WorkspaceApplication.fixture(pid: 300, name: "Agent", isRegular: false).isEligible(ownPID: Self.rutaPID))
        #expect(!WorkspaceApplication.fixture(pid: Self.rutaPID, name: "Ruta").isEligible(ownPID: Self.rutaPID))
    }

    @Test("Converts to RutaCore's RunningApplication")
    func runningApplication() {
        let safari = WorkspaceApplication.fixture(pid: 200, name: "Safari", bundleID: "com.apple.Safari")
        #expect(safari.runningApplication == RunningApplication(pid: 200, bundleID: "com.apple.Safari", name: "Safari"))
    }

    @Test(
        "A name falls back to the executable, then the bundle ID, then the process ID; empty counts as missing",
        arguments: [
            ("Safari", "Safari", "com.apple.Safari", "Safari"),
            (nil, "tool", "com.example.tool", "tool"),
            ("", "tool", "com.example.tool", "tool"),
            (nil, nil, "com.example.tool", "com.example.tool"),
            ("", "", "com.example.tool", "com.example.tool"),
            (nil, nil, nil, "Process 42"),
            ("", "", "", "Process 42"),
        ] as [(String?, String?, String?, String)]
    )
    func displayName(localizedName: String?, executableName: String?, bundleID: String?, expected: String) {
        let name = WorkspaceApplication.displayName(
            localizedName: localizedName, executableName: executableName, bundleID: bundleID, pid: 42)
        #expect(name == expected)
    }

    @Test("Copies the facts out of NSRunningApplication")
    @MainActor
    func fromRunningApplication() {
        // The test runner's own entry. Its values depend on how the tests are
        // launched (a command-line runner isn't registered with Launch Services
        // and reports pid -1), so compare against the source, not constants.
        let current = NSRunningApplication.current
        let copied = WorkspaceApplication(current)

        #expect(copied.pid == current.processIdentifier)
        #expect(copied.bundleID == current.bundleIdentifier)
        #expect(!copied.name.isEmpty)
        #expect(copied.isRegular == (current.activationPolicy == .regular))
        #expect(copied.isHidden == current.isHidden)
    }
}
