import Foundation

/// A version of Ruta that people can download.
public struct AppRelease: Hashable, Sendable {
    /// Its version.
    public let version: AppVersion
    /// The zip archive that holds the app.
    public let archiveURL: URL
    /// The page that says what changed.
    public let notesURL: URL

    /// A release of `version`.
    public init(version: AppVersion, archiveURL: URL, notesURL: URL) {
        self.version = version
        self.archiveURL = archiveURL
        self.notesURL = notesURL
    }
}

/// Why looking for an update, or installing one, failed.
public enum UpdateError: Error, Hashable, Sendable {
    /// No answer: the Mac is offline, say.
    case unreachable
    /// An answer that isn't a release: an error page, or a release without
    /// the archive.
    case unexpectedAnswer
    /// The archive doesn't open, or doesn't hold the version it should.
    case damagedDownload
    /// The app in the archive isn't signed by whoever signed this one.
    case untrustedDownload
    /// The new version needs this macOS version or later.
    case needsNewerSystem(String)
    /// The new app couldn't take this one's place, as when the user can't
    /// change the folder it's in.
    case cannotReplace
}

/// Where Ruta learns about new versions.
public protocol ReleaseProviding: Sendable {
    /// The newest release, which may be the version already running. Asks
    /// over the network, so call it only when the user wants to know.
    func latestRelease() async throws(UpdateError) -> AppRelease
}

/// Puts a new version in place of this one.
public protocol UpdateInstalling: Sendable {
    /// Downloads `release`, checks it, and replaces the app on disk. The
    /// running copy carries on until it quits, and the new version is what
    /// opens next. When this throws, the app on disk is unchanged.
    func install(_ release: AppRelease) async throws(UpdateError)
}
