import Foundation
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Software update", .timeLimit(.minutes(1)))
struct SoftwareUpdateTests {
    /// Counts relaunches, so a test can tell whether Ruta would have quit.
    private final class Relaunches {
        var count = 0
    }

    private let relaunches = Relaunches()

    private static func release(_ version: AppVersion) -> AppRelease {
        AppRelease(
            version: version, archiveURL: URL(filePath: "/release/Ruta.zip"), notesURL: URL(filePath: "/release/notes"))
    }

    private func update(from version: AppVersion, with updates: FakeUpdates) -> SoftwareUpdate {
        SoftwareUpdate(currentVersion: version, releases: updates, installer: updates) { [relaunches] in
            relaunches.count += 1
        }
    }

    // MARK: Checking

    @Test("Asks for nothing until the user checks")
    func staysOffline() {
        let updates = FakeUpdates(latest: .success(Self.release(AppVersion(9, 0, 0))))
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        #expect(update.state == .idle)
        #expect(updates.checkCount == 0)
    }

    @Test("Offers a newer version")
    func findsNewer() async {
        let newer = Self.release(AppVersion(0, 10, 0))
        let update = update(from: AppVersion(0, 9, 0), with: FakeUpdates(latest: .success(newer)))
        update.check()
        #expect(update.state == .checking)
        await waitUntil { !update.isBusy }
        #expect(update.state == .available(newer))
    }

    @Test("Never offers the same or an older version", arguments: [AppVersion(0, 2, 0), AppVersion(0, 1, 9)])
    func upToDate(latest: AppVersion) async {
        let update = update(from: AppVersion(0, 2, 0), with: FakeUpdates(latest: .success(Self.release(latest))))
        update.check()
        await waitUntil { !update.isBusy }
        #expect(update.state == .upToDate)
    }

    @Test("Says when a check failed, and can check again")
    func checkFails() async {
        let updates = FakeUpdates(latest: .failure(.unreachable))
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.check()
        await waitUntil { !update.isBusy }
        #expect(update.state == .failed(.unreachable))

        updates.announce(.success(Self.release(AppVersion(0, 2, 0))))
        update.check()
        await waitUntil { !update.isBusy }
        #expect(update.state == .upToDate)
    }

    @Test("A second check while one is under way does nothing")
    func checksOnce() async {
        let updates = FakeUpdates(latest: .success(Self.release(AppVersion(0, 2, 0))))
        updates.hold()
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.check()
        update.check()
        updates.release()
        await waitUntil { !update.isBusy }
        #expect(updates.checkCount == 1)
    }

    // MARK: Installing

    @Test("Installs the version it offered, then relaunches")
    func installs() async {
        let newer = Self.release(AppVersion(0, 3, 0))
        let updates = FakeUpdates(latest: .success(newer))
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.check()
        await waitUntil { !update.isBusy }

        updates.hold()
        update.install()
        #expect(update.state == .installing(newer))
        #expect(relaunches.count == 0)
        // Neither starts over while the install runs.
        update.install()
        update.check()

        updates.release()
        while relaunches.count == 0 { await Task.yield() }
        #expect(updates.installed == [newer])
        #expect(updates.checkCount == 1)
    }

    @Test("A failed install says why and doesn't relaunch")
    func installFails() async {
        let updates = FakeUpdates(latest: .success(Self.release(AppVersion(0, 3, 0))))
        updates.failInstalls(with: .untrustedDownload)
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.check()
        await waitUntil { !update.isBusy }
        update.install()
        await waitUntil { !update.isBusy }
        #expect(update.state == .failed(.untrustedDownload))
        #expect(relaunches.count == 0)
    }

    @Test("Installs nothing when nothing was offered")
    func installsOnlyWhatWasOffered() async {
        let updates = FakeUpdates(latest: .success(Self.release(AppVersion(0, 2, 0))))
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.install()
        update.check()
        await waitUntil { !update.isBusy }
        update.install()
        #expect(updates.installed.isEmpty)
        #expect(update.state == .upToDate)
    }

    // MARK: Moving on

    @Test("Forgets a finished check, but keeps an update on offer")
    func dismisses() async {
        let updates = FakeUpdates(latest: .success(Self.release(AppVersion(0, 2, 0))))
        let update = update(from: AppVersion(0, 2, 0), with: updates)
        update.check()
        await waitUntil { !update.isBusy }
        update.dismissResult()
        #expect(update.state == .idle)

        let newer = Self.release(AppVersion(0, 3, 0))
        updates.announce(.success(newer))
        update.check()
        await waitUntil { !update.isBusy }
        update.dismissResult()
        #expect(update.state == .available(newer))
    }
}
