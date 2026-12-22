import Observation
import RutaCore
import os

/// Updating Ruta from inside the app: looks for a newer version when the
/// user asks, and installs it when they say so.
///
/// It never looks on its own. Ruta promises that it only goes online when the
/// user checks for updates (`OnboardingPrivacyNote`), and it doesn't poll.
@Observable
public final class SoftwareUpdate {
    /// What the UI shows.
    public enum State: Hashable, Sendable {
        /// Nothing asked for yet.
        case idle
        /// Asking for the newest release.
        case checking
        /// This is the newest version.
        case upToDate
        /// There's a newer version to install.
        case available(AppRelease)
        /// Installing it. Ruta quits and opens again when it's done.
        case installing(AppRelease)
        /// Checking or installing failed.
        case failed(UpdateError)
    }

    /// How far the update has come.
    public private(set) var state = State.idle

    @ObservationIgnored private let currentVersion: AppVersion
    @ObservationIgnored private let releases: any ReleaseProviding
    @ObservationIgnored private let installer: any UpdateInstalling
    @ObservationIgnored private let relaunch: () -> Void
    @ObservationIgnored private let logger = Logger.ruta(.updates)

    /// - Parameters:
    ///   - currentVersion: The running version. Only a newer one is offered.
    ///   - releases: Where new versions are announced.
    ///   - installer: Puts a new version in place.
    ///   - relaunch: Quits Ruta and opens it again, once the new version is
    ///     in place.
    public init(
        currentVersion: AppVersion, releases: any ReleaseProviding, installer: any UpdateInstalling,
        relaunch: @escaping () -> Void
    ) {
        self.currentVersion = currentVersion
        self.releases = releases
        self.installer = installer
        self.relaunch = relaunch
    }

    /// Whether a check or an install is under way. Neither can start then.
    public var isBusy: Bool {
        switch state {
        case .checking, .installing: true
        case .idle, .upToDate, .available, .failed: false
        }
    }

    /// Looks for a newer version. Does nothing while busy.
    public func check() {
        guard !isBusy else { return }
        state = .checking
        Task {
            do throws(UpdateError) {
                let latest = try await releases.latestRelease()
                logger.info(
                    "Running \(self.currentVersion, privacy: .public), newest is \(latest.version, privacy: .public)")
                state = latest.version > currentVersion ? .available(latest) : .upToDate
            } catch {
                fail(error, whileTryingTo: "check for updates")
            }
        }
    }

    /// Installs the version found, then quits Ruta and opens it again. Does
    /// nothing unless one is ``State/available(_:)``.
    public func install() {
        guard case .available(let release) = state else { return }
        state = .installing(release)
        Task {
            do throws(UpdateError) {
                try await installer.install(release)
                logger.notice("Installed \(release.version, privacy: .public), relaunching")
                relaunch()
            } catch {
                fail(error, whileTryingTo: "install the update")
            }
        }
    }

    /// Forgets how the last check went, for when the user has seen it: "you
    /// have the latest version" may no longer be true the next time they look.
    /// An update that was found stays on offer.
    public func dismissResult() {
        switch state {
        case .upToDate, .failed: state = .idle
        case .idle, .checking, .available, .installing: break
        }
    }

    private func fail(_ error: UpdateError, whileTryingTo action: String) {
        logger.error("Couldn't \(action, privacy: .public): \(String(describing: error), privacy: .public)")
        state = .failed(error)
    }
}
