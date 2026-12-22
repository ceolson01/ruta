import Foundation
import RutaCore
import os

private let logger = Logger.ruta(.updates)
private let signposter = OSSignposter.rutaPointsOfInterest

/// Ruta's ``UpdateInstalling``: downloads a release and swaps it with the app
/// on disk.
///
/// Everything happens in a temporary folder until the new app has passed
/// every check. The swap is the last step and all or nothing, so a failure at
/// any point leaves the installed app as it was.
public struct AppBundleUpdater: UpdateInstalling {
    private let app: URL

    /// - Parameter app: The installed app, the one to replace.
    public init(app: URL) {
        self.app = app
    }

    /// Downloads, unpacks and checks `release`, then puts it in place.
    @concurrent
    public func install(_ release: AppRelease) async throws(UpdateError) {
        let interval = signposter.beginInterval("Update", id: signposter.makeSignpostID())
        defer { signposter.endInterval("Update", interval) }

        // On the app's own volume, because a swap can't cross volumes.
        guard
            let folder = try? FileManager.default.url(
                for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        else { throw .cannotReplace }
        defer { try? FileManager.default.removeItem(at: folder) }

        let archive = try await download(release.archiveURL, into: folder)
        let update = try await unpack(archive, into: folder.appending(path: "Unpacked", directoryHint: .isDirectory))
        try check(update, is: release)
        do {
            // Without the option, the new app would inherit the old one's
            // attributes, such as the mark macOS puts on browser downloads.
            _ = try FileManager.default.replaceItemAt(app, withItemAt: update, options: .usingNewMetadataOnly)
        } catch {
            logger.error("Couldn't replace the app: \(error, privacy: .public)")
            throw .cannotReplace
        }
    }

    /// Downloads the archive at `url` and returns where it is in `folder`.
    private func download(_ url: URL, into folder: URL) async throws(UpdateError) -> URL {
        let file: URL
        let response: URLResponse
        do {
            (file, response) = try await URLSession.updates.download(from: url)
        } catch {
            logger.error("The download failed: \(error, privacy: .public)")
            throw .unreachable
        }
        let archive = folder.appending(path: "Update.zip")
        guard response.isSuccess, (try? FileManager.default.moveItem(at: file, to: archive)) != nil else {
            throw .unexpectedAnswer
        }
        return archive
    }

    /// Unpacks `archive` into `folder` and returns the one app in it.
    ///
    /// Uses `ditto`, the tool that makes the archives: Foundation can't open
    /// a zip, and `ditto` keeps what a signature covers, such as symlinks.
    private func unpack(_ archive: URL, into folder: URL) async throws(UpdateError) -> URL {
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", archive.path(percentEncoded: false), folder.path(percentEncoded: false)]
        ditto.standardError = FileHandle.nullDevice
        let succeeded = await withCheckedContinuation { continuation in
            ditto.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do {
                try ditto.run()
            } catch {
                // It never started, so the handler won't be called.
                continuation.resume(returning: false)
            }
        }
        let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let apps = (contents ?? []).filter { $0.pathExtension == "app" }
        guard succeeded, let update = apps.first, apps.count == 1 else { throw .damagedDownload }
        return update
    }

    /// Checks that `update` comes from whoever signed this app, is the
    /// version promised, and runs on this macOS.
    ///
    /// The version matters even when the signature is right: an old release
    /// is signed too, and passing one off as new would bring its bugs back.
    private func check(_ update: URL, is release: AppRelease) throws(UpdateError) {
        guard
            let installed = CodeSignature(of: app), let signature = CodeSignature(of: update),
            signature.isSignedLike(installed)
        else {
            logger.error("The download isn't signed like this app")
            throw .untrustedDownload
        }
        guard
            let data = try? Data(contentsOf: update.appending(path: "Contents/Info.plist")),
            let info = try? PropertyListDecoder().decode(Info.self, from: data),
            AppVersion(info.version) == release.version
        else { throw .damagedDownload }
        if let needed = info.minimumSystem, let version = AppVersion(needed), version > .runningSystem {
            throw .needsNewerSystem(needed)
        }
    }

    /// The parts of an app's Info.plist the checks read.
    private struct Info: Decodable {
        let version: String
        let minimumSystem: String?

        enum CodingKeys: String, CodingKey {
            case version = "CFBundleShortVersionString"
            case minimumSystem = "LSMinimumSystemVersion"
        }
    }
}

extension AppVersion {
    /// The version of macOS this is running on.
    fileprivate static var runningSystem: AppVersion {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return AppVersion(version.majorVersion, version.minorVersion, version.patchVersion)
    }
}
