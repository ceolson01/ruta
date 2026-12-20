import Foundation
import RutaCore
import ServiceManagement
import os

private let logger = Logger.ruta(.loginItem)

/// Ruta's ``LoginItemManaging``: the app itself as a login item, through
/// `SMAppService.mainApp`.
///
/// The system keeps one entry per bundle identifier, so Ruta and Ruta Dev,
/// which are separate apps to macOS, register separately: turning one on
/// leaves the other as it was.
///
/// ## Threading
/// Reading the status is a quick question to the system (about a
/// millisecond), so it's answered where it's asked. Registering and
/// unregistering wait while the system records the change, so they run off
/// the caller's actor (`@concurrent`), and the switch the user just clicked
/// keeps animating meanwhile.
///
/// ## Errors
/// The system reports "already registered" and "not registered" as errors.
/// Both mean the change the caller asked for is already in place, so they
/// aren't errors here (see ``failure(for:alreadyDoneCode:)``).
public struct MainAppLoginItem: LoginItemManaging {
    private let api: LoginItemServiceAPI

    /// Ruta's own login item.
    public init() {
        self.init(api: .mainApp)
    }

    /// A login item backed by `api`, so tests can substitute the system
    /// calls.
    init(api: LoginItemServiceAPI) {
        self.api = api
    }

    /// Where Ruta stands right now, read fresh from the system.
    public var status: LoginItemStatus {
        LoginItemStatus(api.status())
    }

    /// Adds Ruta to the login items, off the caller's actor.
    @concurrent
    public func register() async throws(LoginItemError) {
        do {
            try api.register()
            logger.notice("Registered as a login item")
        } catch {
            guard let failure = Self.failure(for: error, alreadyDoneCode: kSMErrorAlreadyRegistered) else {
                logger.info("Already registered as a login item")
                return
            }
            Self.log(error, whileTryingTo: "register")
            throw failure
        }
    }

    /// Removes Ruta from the login items, off the caller's actor.
    @concurrent
    public func unregister() async throws(LoginItemError) {
        do {
            try await api.unregister()
            logger.notice("Unregistered as a login item")
        } catch {
            guard let failure = Self.failure(for: error, alreadyDoneCode: kSMErrorJobNotFound) else {
                logger.info("Already not a login item")
                return
            }
            Self.log(error, whileTryingTo: "unregister")
            throw failure
        }
    }

    /// Opens Login Items & Extensions in System Settings.
    public func openLoginItemsSettings() {
        api.openSettings()
    }

    // MARK: Errors

    /// What an error from ServiceManagement means for Ruta, or nil when it
    /// says the change was already in place.
    ///
    /// - Parameters:
    ///   - error: What the system threw.
    ///   - alreadyDoneCode: The ServiceManagement error code that means
    ///     there was nothing to do: `kSMErrorAlreadyRegistered` when
    ///     registering, `kSMErrorJobNotFound` when unregistering.
    static func failure(for error: any Error, alreadyDoneCode: Int) -> LoginItemError? {
        let error = error as NSError
        guard error.domain == SMAppServiceErrorDomain else {
            return .failed(code: error.code)
        }
        switch error.code {
        case alreadyDoneCode: return nil
        case kSMErrorLaunchDeniedByUser: return .requiresApproval
        case kSMErrorInvalidSignature: return .invalidSignature
        default: return .failed(code: error.code)
        }
    }

    /// Logs everything the system said about a failure. None of it is
    /// private: it describes Ruta's own login item.
    private static func log(_ error: any Error, whileTryingTo action: String) {
        let error = error as NSError
        logger.error(
            "Couldn't \(action, privacy: .public) as a login item: \(error.domain, privacy: .public) \(error.code, privacy: .public), \(error.localizedDescription, privacy: .public)"
        )
    }
}

extension LoginItemStatus {
    /// The status the system reports, in Ruta's terms.
    ///
    /// A status added in a later macOS is taken as ``notFound``: the setting
    /// then shows as off, and turning it on asks the system again.
    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled: self = .enabled
        case .notRegistered: self = .notRegistered
        case .requiresApproval: self = .requiresApproval
        case .notFound: self = .notFound
        @unknown default: self = .notFound
        }
    }
}
