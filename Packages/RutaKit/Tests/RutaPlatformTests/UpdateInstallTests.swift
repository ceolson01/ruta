import Foundation
import RutaCore
import Testing

@testable import RutaPlatform

/// Installs real, signed app bundles from real archives, in a temporary
/// folder. `file:` URLs stand in for GitHub, so nothing goes online.
///
/// The apps are signed ad hoc, with a designated requirement that names only
/// the bundle ID. That stands in for a certificate: "signed by the same
/// person" becomes "has the same bundle ID", which needs no keychain.
@Suite("Installing an update", .timeLimit(.minutes(1)))
final class UpdateInstallTests {
    private let folder: URL
    private let installed: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "RutaUpdateTests-\(UUID().uuidString)")
        installed = folder.appending(path: "Applications/Ruta.app")
        try Self.makeApp(at: installed, version: "0.2.0")
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Fixtures

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "\(tool) failed")
    }

    /// Makes a signed app with the parts the updater looks at.
    private static func makeApp(
        at app: URL, version: String, bundleID: String = "com.example.ruta", minimumSystem: String = "26.0"
    ) throws {
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(
            at: contents.appending(path: "MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: URL(filePath: "/usr/bin/true"), to: contents.appending(path: "MacOS/Ruta"))
        let info = [
            "CFBundleExecutable": "Ruta", "CFBundleIdentifier": bundleID, "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version, "LSMinimumSystemVersion": minimumSystem,
        ]
        try PropertyListEncoder().encode(info).write(to: contents.appending(path: "Info.plist"))
        try run(
            "/usr/bin/codesign",
            ["--force", "--sign", "-", "-r=designated => identifier \"\(bundleID)\"", app.path(percentEncoded: false)])
    }

    /// Archives an app made with `makeApp`, after `change` has had its way
    /// with it, as a release of `announced`.
    private func release(
        _ version: String, announced: AppVersion = AppVersion(0, 3, 0), bundleID: String = "com.example.ruta",
        minimumSystem: String = "26.0", change: (URL) throws -> Void = { _ in }
    ) throws -> AppRelease {
        let app = folder.appending(path: "Release/Ruta.app")
        try Self.makeApp(at: app, version: version, bundleID: bundleID, minimumSystem: minimumSystem)
        try change(app)
        let archive = folder.appending(path: "Ruta.zip")
        try Self.run(
            "/usr/bin/ditto",
            ["-c", "-k", "--keepParent", app.path(percentEncoded: false), archive.path(percentEncoded: false)])
        return AppRelease(version: announced, archiveURL: archive, notesURL: archive)
    }

    private var installedVersion: String? {
        let info = try? Data(contentsOf: installed.appending(path: "Contents/Info.plist"))
        let values = info.flatMap { try? PropertyListDecoder().decode([String: String].self, from: $0) }
        return values?["CFBundleShortVersionString"]
    }

    // MARK: Tests

    @Test("Puts the new version in place, still validly signed")
    func installs() async throws {
        let release = try release("0.3.0")
        try await AppBundleUpdater(app: installed).install(release)
        #expect(installedVersion == "0.3.0")
        try Self.run("/usr/bin/codesign", ["--verify", "--strict", installed.path(percentEncoded: false)])
        // Nothing left beside it.
        let neighbours = try FileManager.default.contentsOfDirectory(
            atPath: installed.deletingLastPathComponent().path(percentEncoded: false))
        #expect(neighbours == ["Ruta.app"])
    }

    @Test("Doesn't pass the browser-download mark on to the new version")
    func dropsQuarantine() async throws {
        // macOS blocks an app that isn't notarized while it carries the mark.
        // The user has already allowed this one, and shouldn't have to again.
        let mark = "com.apple.quarantine"
        let path = installed.path(percentEncoded: false)
        try Self.run("/usr/bin/xattr", ["-w", mark, "0083;00000000;Safari;", path])
        let release = try release("0.3.0")
        try await AppBundleUpdater(app: installed).install(release)
        #expect(installedVersion == "0.3.0")
        #expect(getxattr(path, mark, nil, 0, 0, 0) == -1)
    }

    @Test("Refuses an app signed by someone else")
    func otherSigner() async throws {
        let release = try release("0.3.0", bundleID: "com.example.impostor")
        await #expect(throws: UpdateError.untrustedDownload) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Refuses an app changed after it was signed")
    func tampered() async throws {
        let release = try release("0.3.0") { app in
            let info = app.appending(path: "Contents/Info.plist")
            try (Data(contentsOf: info) + Data("\n".utf8)).write(to: info)
        }
        await #expect(throws: UpdateError.untrustedDownload) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Refuses an old release passed off as a new one")
    func rollback() async throws {
        let release = try release("0.1.0", announced: AppVersion(0, 3, 0))
        await #expect(throws: UpdateError.damagedDownload) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Refuses a version this macOS can't run")
    func newerSystem() async throws {
        let release = try release("0.3.0", minimumSystem: "99.0")
        await #expect(throws: UpdateError.needsNewerSystem("99.0")) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Refuses an archive that doesn't open")
    func damaged() async throws {
        let archive = folder.appending(path: "Ruta.zip")
        try Data("not a zip".utf8).write(to: archive)
        let release = AppRelease(version: AppVersion(0, 3, 0), archiveURL: archive, notesURL: archive)
        await #expect(throws: UpdateError.damagedDownload) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Says when the download can't be reached")
    func unreachable() async {
        let missing = folder.appending(path: "Missing.zip")
        let release = AppRelease(version: AppVersion(0, 3, 0), archiveURL: missing, notesURL: missing)
        await #expect(throws: UpdateError.unreachable) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }

    @Test("Leaves the app alone when its folder can't be changed")
    func readOnlyFolder() async throws {
        let release = try release("0.3.0")
        let applications = installed.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: applications)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: applications) }
        await #expect(throws: UpdateError.cannotReplace) {
            try await AppBundleUpdater(app: installed).install(release)
        }
        #expect(installedVersion == "0.2.0")
    }
}
