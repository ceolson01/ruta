import AppKit
import RutaFeatures

/// Lets the user know how each command went, so a key press never fails
/// silently.
///
/// Follows ``CommandDispatcher/results()`` and acts on each outcome's
/// ``CommandOutcome/feedback``: a command that did nothing, or only part of
/// what was asked, beeps; one that needs Accessibility access opens
/// onboarding. The dispatcher has already logged every outcome, including
/// which app refused access, so nothing more is logged here.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when quitting; both are
/// idempotent.
final class CommandFeedback {
    private let dispatcher: CommandDispatcher
    private let scenes: ScenePresenter
    /// Follows the dispatcher's results while started.
    private var updates: Task<Void, Never>?

    /// Feedback for `dispatcher`'s commands, opening onboarding through `scenes`.
    init(dispatcher: CommandDispatcher, scenes: ScenePresenter) {
        self.dispatcher = dispatcher
        self.scenes = scenes
    }

    /// Stops following results, so a released instance leaves no task behind.
    isolated deinit {
        updates?.cancel()
    }

    /// Starts giving feedback. Does nothing if already started.
    func start() {
        guard updates == nil else { return }
        let results = dispatcher.results()
        updates = Task { [weak self] in
            for await result in results {
                guard !Task.isCancelled else { return }
                self?.present(result.outcome.feedback)
            }
        }
    }

    /// Stops giving feedback.
    func stop() {
        updates?.cancel()
        updates = nil
    }

    private func present(_ feedback: UserFeedback) {
        switch feedback {
        case .silent: break
        case .alert: NSSound.beep()
        case .requestAccess: scenes.showOnboarding()
        }
    }
}
