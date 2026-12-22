import Foundation
import RutaCore
import Synchronization

/// A ``ReleaseProviding`` and ``UpdateInstalling`` held in memory, standing
/// in for GitHub and the app on disk.
///
/// Each answers with the result the test sets. Calls can be held midway
/// (``hold()``), so a test can act while one is in progress.
nonisolated final class FakeUpdates: ReleaseProviding, UpdateInstalling {
    private struct State {
        var latest: Result<AppRelease, UpdateError>
        var installError: UpdateError?
        var checkCount = 0
        var installed: [AppRelease] = []
        var isHolding = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>

    init(latest: Result<AppRelease, UpdateError>) {
        state = Mutex(State(latest: latest))
    }

    /// How many times the newest release was asked for.
    var checkCount: Int { state.withLock { $0.checkCount } }
    /// The releases asked to be installed, in order.
    var installed: [AppRelease] { state.withLock { $0.installed } }

    /// Changes what the next check finds.
    func announce(_ latest: Result<AppRelease, UpdateError>) {
        state.withLock { $0.latest = latest }
    }

    /// Makes every install throw `error`.
    func failInstalls(with error: UpdateError) {
        state.withLock { $0.installError = error }
    }

    /// From now on, every call waits until ``release()``.
    func hold() {
        state.withLock { $0.isHolding = true }
    }

    /// Lets every waiting call finish, and stops holding new ones.
    func release() {
        let held = state.withLock { state in
            state.isHolding = false
            defer { state.held = [] }
            return state.held
        }
        for call in held {
            call.resume()
        }
    }

    func latestRelease() async throws(UpdateError) -> AppRelease {
        state.withLock { $0.checkCount += 1 }
        await waitWhileHeld()
        return try state.withLock { $0.latest }.get()
    }

    func install(_ release: AppRelease) async throws(UpdateError) {
        state.withLock { $0.installed.append(release) }
        await waitWhileHeld()
        if let error = state.withLock({ $0.installError }) { throw error }
    }

    private func waitWhileHeld() async {
        await withCheckedContinuation { continuation in
            let isHolding = state.withLock { state in
                if state.isHolding { state.held.append(continuation) }
                return state.isHolding
            }
            if !isHolding { continuation.resume() }
        }
    }
}
