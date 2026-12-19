import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Workspace snapshot")
struct WindowWorkspaceSnapshotTests {
    typealias Application = WorkspaceSnapshot.Application

    static let rutaPID: ProcessID = 1
    static let ruta = Application(
        app: RunningApplication(pid: rutaPID, bundleID: "com.curtisolson.Ruta", name: "Ruta"),
        isRegular: true, isHidden: false)
    static let safari = Application(app: WindowFixtures.safari, isRegular: true, isHidden: false)
    static let terminal = Application(app: WindowFixtures.terminal, isRegular: true, isHidden: false)
    static let hiddenNotes = Application(app: WindowFixtures.notes, isRegular: true, isHidden: true)
    static let menuExtra = Application(
        app: RunningApplication(pid: 400, bundleID: "com.example.MenuExtra", name: "Menu Extra"),
        isRegular: false, isHidden: false)

    static func snapshot(
        _ applications: [Application] = [ruta, terminal, safari, hiddenNotes, menuExtra],
        frontmost: ProcessID? = nil
    ) -> WorkspaceSnapshot {
        WorkspaceSnapshot(applications: applications, frontmostPID: frontmost, excluding: rutaPID)
    }

    // MARK: Excluding Ruta

    @Test("Ruta's own process is dropped at the source")
    func excludesRuta() {
        let snapshot = Self.snapshot()
        #expect(!snapshot.applications.contains(Self.ruta))
        #expect(!snapshot.regularApplications.contains(Self.ruta.app))
        #expect(!snapshot.layoutCandidates(limitedTo: nil).contains(Self.ruta.app))
        #expect(snapshot.layoutCandidates(limitedTo: [Self.rutaPID]).isEmpty)
    }

    // MARK: Frontmost app

    @Test("The frontmost regular app is returned")
    func frontmost() {
        #expect(Self.snapshot(frontmost: WindowFixtures.safari.pid).frontmostApplication == WindowFixtures.safari)
    }

    @Test(
        "There's no frontmost app when Ruta, a non-regular app, or nothing is in front",
        arguments: [rutaPID, 400, 9999, nil] as [ProcessID?]
    )
    func noFrontmost(pid: ProcessID?) {
        #expect(Self.snapshot(frontmost: pid).frontmostApplication == nil)
    }

    @Test("Ruta in front leaves no frontmost pid, so no window is marked focused")
    func rutaInFrontClearsPID() {
        #expect(Self.snapshot(frontmost: Self.rutaPID).frontmostPID == nil)
    }

    // MARK: Running applications

    @Test("Running apps are the regular ones, hidden included, sorted by name")
    func regularApplications() {
        #expect(Self.snapshot().regularApplications.map(\.name) == ["Notes", "Safari", "Terminal"])
    }

    @Test("Names sort the way Finder sorts them, then by process ID")
    func nameOrder() {
        func app(_ pid: ProcessID, _ name: String) -> Application {
            Application(app: RunningApplication(pid: pid, bundleID: nil, name: name), isRegular: true, isHidden: false)
        }
        let apps = [app(12, "App 10"), app(11, "app 2"), app(13, "Zed"), app(10, "Zed")]
        let sorted = Self.snapshot(apps).regularApplications
        #expect(sorted.map(\.pid) == [11, 12, 10, 13])
    }

    // MARK: Layout candidates

    @Test("Layout candidates are regular, visible apps, in AppKit's order")
    func candidates() {
        let candidates = Self.snapshot().layoutCandidates(limitedTo: nil)
        #expect(candidates == [WindowFixtures.terminal, WindowFixtures.safari])
    }

    @Test("Candidates can be limited to some processes")
    func limitedCandidates() {
        let snapshot = Self.snapshot()
        #expect(snapshot.layoutCandidates(limitedTo: [WindowFixtures.safari.pid]) == [WindowFixtures.safari])
        // Limiting never brings back a hidden or non-regular app.
        #expect(snapshot.layoutCandidates(limitedTo: [WindowFixtures.notes.pid, 400]).isEmpty)
        #expect(snapshot.layoutCandidates(limitedTo: []).isEmpty)
    }

    // MARK: Display names

    @Test(
        "An app's name falls back to its bundle ID, then its process ID",
        arguments: [
            ("Safari", "com.apple.Safari", "Safari"),
            (nil, "com.example.tool", "com.example.tool"),
            ("", "com.example.tool", "com.example.tool"),
            (nil, nil, "Process 42"),
        ] as [(String?, String?, String)]
    )
    func displayName(localizedName: String?, bundleID: String?, expected: String) {
        #expect(Application.displayName(localizedName: localizedName, bundleID: bundleID, pid: 42) == expected)
    }
}
