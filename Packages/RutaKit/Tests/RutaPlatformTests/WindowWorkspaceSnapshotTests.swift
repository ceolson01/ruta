import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Workspace snapshot")
struct WindowWorkspaceSnapshotTests {
    static let rutaPID: ProcessID = 1
    static let ruta = WorkspaceApplication.fixture(pid: rutaPID, name: "Ruta", bundleID: "com.curtisolson.Ruta")
    static let safari = WorkspaceApplication.fixture(WindowFixtures.safari)
    static let terminal = WorkspaceApplication.fixture(WindowFixtures.terminal)
    static let hiddenNotes = WorkspaceApplication.fixture(WindowFixtures.notes, isHidden: true)
    static let menuExtra = WorkspaceApplication.fixture(
        pid: 400, name: "Menu Extra", bundleID: "com.example.MenuExtra", isRegular: false)

    static func snapshot(
        _ applications: [WorkspaceApplication] = [ruta, terminal, safari, hiddenNotes, menuExtra],
        frontmost: ProcessID? = nil
    ) -> WorkspaceSnapshot {
        WorkspaceSnapshot(applications: applications, frontmostPID: frontmost, excluding: rutaPID)
    }

    // MARK: Eligible apps

    @Test("Only eligible apps are kept: Ruta and apps that aren't regular are dropped at the source")
    func keepsEligible() {
        let snapshot = Self.snapshot()
        #expect(snapshot.applications == [Self.terminal, Self.safari, Self.hiddenNotes])
        #expect(!snapshot.applicationsByName.contains(Self.ruta.runningApplication))
        #expect(!snapshot.layoutCandidates(limitedTo: nil).contains(Self.ruta.runningApplication))
        #expect(snapshot.layoutCandidates(limitedTo: [Self.rutaPID]).isEmpty)
    }

    // MARK: Frontmost app

    @Test("The frontmost eligible app is returned")
    func frontmost() {
        let snapshot = Self.snapshot(frontmost: WindowFixtures.safari.pid)
        #expect(snapshot.frontmostApplication == WindowFixtures.safari)
        #expect(snapshot.frontmostPID == WindowFixtures.safari.pid)
    }

    @Test(
        "There's no frontmost app when Ruta, a non-regular app, or nothing is in front",
        arguments: [rutaPID, 400, 9999, nil] as [ProcessID?]
    )
    func noFrontmost(pid: ProcessID?) {
        let snapshot = Self.snapshot(frontmost: pid)
        #expect(snapshot.frontmostApplication == nil)
        // So no window is marked focused either.
        #expect(snapshot.frontmostPID == nil)
    }

    // MARK: Running applications

    @Test("Running apps are the eligible ones, hidden included, sorted by name")
    func applicationsByName() {
        #expect(Self.snapshot().applicationsByName.map(\.name) == ["Notes", "Safari", "Terminal"])
    }

    @Test("Names sort the way Finder sorts them, then by process ID")
    func nameOrder() {
        let apps = [
            WorkspaceApplication.fixture(pid: 12, name: "App 10"),
            WorkspaceApplication.fixture(pid: 11, name: "app 2"),
            WorkspaceApplication.fixture(pid: 13, name: "Zed"),
            WorkspaceApplication.fixture(pid: 10, name: "Zed"),
        ]
        let sorted = Self.snapshot(apps).applicationsByName
        #expect(sorted.map(\.pid) == [11, 12, 10, 13])
    }

    // MARK: Layout candidates

    @Test("Layout candidates are eligible, visible apps, in AppKit's order")
    func candidates() {
        let candidates = Self.snapshot().layoutCandidates(limitedTo: nil)
        #expect(candidates == [WindowFixtures.terminal, WindowFixtures.safari])
    }

    @Test("Hidden apps are the eligible ones the user hid, which are never candidates")
    func hiddenApplications() {
        let snapshot = Self.snapshot()
        #expect(snapshot.hiddenApplications == [WindowFixtures.notes])
        #expect(!snapshot.layoutCandidates(limitedTo: nil).contains(WindowFixtures.notes))
        // A hidden app that isn't regular was never eligible in the first place.
        let hiddenExtra = WorkspaceApplication.fixture(
            pid: 500, name: "Hidden Extra", isRegular: false, isHidden: true)
        #expect(Self.snapshot([Self.safari, hiddenExtra]).hiddenApplications.isEmpty)
    }

    @Test("Candidates can be limited to some processes")
    func limitedCandidates() {
        let snapshot = Self.snapshot()
        #expect(snapshot.layoutCandidates(limitedTo: [WindowFixtures.safari.pid]) == [WindowFixtures.safari])
        // Limiting never brings back a hidden or non-regular app.
        #expect(snapshot.layoutCandidates(limitedTo: [WindowFixtures.notes.pid, 400]).isEmpty)
        #expect(snapshot.layoutCandidates(limitedTo: []).isEmpty)
    }
}
