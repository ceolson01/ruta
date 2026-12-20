import Foundation

/// A failure the harness can explain in a sentence: Ruta isn't running, a wait
/// ran out, the host didn't start. Printed as is.
struct E2EError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// Runs `body`, giving up with an error after `seconds`.
///
/// Every wait in the harness is event-driven: it suspends until something
/// happens (a file changes, a line arrives, an app activates). This is the one
/// timer, there only so that an event which never comes becomes a clear
/// failure instead of a hang.
///
/// - Parameter what: Finishes the sentence "Timed out waiting for …".
func withDeadline<T: Sendable>(
    _ seconds: Double, waitingFor what: String, _ body: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await body() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw E2EError("Timed out after \(Int(seconds)) s waiting for \(what).")
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { throw E2EError("Nothing to wait for: \(what).") }
        return first
    }
}
