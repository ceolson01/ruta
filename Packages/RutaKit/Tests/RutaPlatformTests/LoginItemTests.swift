import Foundation
import RutaCore
import ServiceManagement
import Synchronization
import Testing

@testable import RutaPlatform

/// Stand-ins for the ServiceManagement calls, so no test ever changes the
/// Mac's real login items. Each call can be made to throw a given error, and
/// the fake counts the calls.
private final class FakeService: Sendable {
    private struct State {
        var status = SMAppService.Status.notRegistered
        var registerError: NSError?
        var unregisterError: NSError?
        var registers = 0
        var unregisters = 0
        var settingsOpened = 0
    }

    private let state = Mutex(State())

    var status: SMAppService.Status {
        get { state.withLock { $0.status } }
        set { state.withLock { $0.status = newValue } }
    }

    var registerError: NSError? {
        get { state.withLock { $0.registerError } }
        set { state.withLock { $0.registerError = newValue } }
    }

    var unregisterError: NSError? {
        get { state.withLock { $0.unregisterError } }
        set { state.withLock { $0.unregisterError = newValue } }
    }

    var registers: Int { state.withLock { $0.registers } }
    var unregisters: Int { state.withLock { $0.unregisters } }
    var settingsOpened: Int { state.withLock { $0.settingsOpened } }

    var api: LoginItemServiceAPI {
        LoginItemServiceAPI(
            status: { [self] in status },
            register: { [self] in
                let error = state.withLock { state in
                    state.registers += 1
                    return state.registerError
                }
                if let error { throw error }
            },
            unregister: { [self] in
                let error = state.withLock { state in
                    state.unregisters += 1
                    return state.unregisterError
                }
                if let error { throw error }
            },
            openSettings: { [self] in state.withLock { $0.settingsOpened += 1 } }
        )
    }
}

/// An error as ServiceManagement reports it.
private func serviceError(_ code: Int) -> NSError {
    NSError(domain: SMAppServiceErrorDomain, code: code)
}

@Suite("Login item")
struct LoginItemTests {
    @Test(
        "The system's status in Ruta's terms",
        arguments: [
            (SMAppService.Status.enabled, LoginItemStatus.enabled),
            (.notRegistered, .notRegistered),
            (.requiresApproval, .requiresApproval),
            (.notFound, .notFound),
        ])
    func status(system: SMAppService.Status, expected: LoginItemStatus) {
        let service = FakeService()
        service.status = system
        #expect(MainAppLoginItem(api: service.api).status == expected)
    }

    @Test("Registering and unregistering call the system")
    func registerAndUnregister() async throws {
        let service = FakeService()
        let loginItem = MainAppLoginItem(api: service.api)
        try await loginItem.register()
        try await loginItem.unregister()
        #expect(service.registers == 1)
        #expect(service.unregisters == 1)
    }

    @Test("Already registered isn't an error when registering")
    func alreadyRegistered() async throws {
        let service = FakeService()
        service.registerError = serviceError(kSMErrorAlreadyRegistered)
        try await MainAppLoginItem(api: service.api).register()
    }

    @Test("Not registered isn't an error when unregistering")
    func alreadyUnregistered() async throws {
        let service = FakeService()
        service.unregisterError = serviceError(kSMErrorJobNotFound)
        try await MainAppLoginItem(api: service.api).unregister()
    }

    @Test(
        "Registering fails with the error that says what to do",
        arguments: [
            (serviceError(kSMErrorLaunchDeniedByUser), LoginItemError.requiresApproval),
            (serviceError(kSMErrorInvalidSignature), .invalidSignature),
            (serviceError(kSMErrorInternalFailure), .failed(code: kSMErrorInternalFailure)),
            // "Not found" means done only when unregistering.
            (serviceError(kSMErrorJobNotFound), .failed(code: kSMErrorJobNotFound)),
            // Codes are ServiceManagement's only in its own domain.
            (
                NSError(domain: NSPOSIXErrorDomain, code: kSMErrorInvalidSignature),
                .failed(code: kSMErrorInvalidSignature)
            ),
        ])
    func registerFails(error: NSError, expected: LoginItemError) async {
        let service = FakeService()
        service.registerError = error
        await #expect(throws: expected) {
            try await MainAppLoginItem(api: service.api).register()
        }
    }

    @Test("Unregistering fails with the system's error")
    func unregisterFails() async {
        let service = FakeService()
        // "Already registered" means done only when registering.
        service.unregisterError = serviceError(kSMErrorAlreadyRegistered)
        await #expect(throws: LoginItemError.failed(code: kSMErrorAlreadyRegistered)) {
            try await MainAppLoginItem(api: service.api).unregister()
        }
    }

    @Test("Opening Login Items opens System Settings")
    func openSettings() {
        let service = FakeService()
        MainAppLoginItem(api: service.api).openLoginItemsSettings()
        #expect(service.settingsOpened == 1)
    }
}
