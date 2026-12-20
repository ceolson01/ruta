import Observation
import RutaCore
import os

/// Whether Ruta opens at login, kept for the UI, and the switch that
/// changes it.
///
/// The system's login items are the source of truth
/// (``LoginItemManaging``), and the user can change them in System Settings
/// whenever they like. macOS doesn't announce such a change, so the app calls
/// ``refresh()`` at the moments one may have happened: when a view showing
/// the setting appears, and when Ruta becomes the active app, which is when
/// the user comes back from System Settings. Nothing checks on a schedule.
///
/// ## What the UI shows
/// ``isOn`` is the switch, and ``state`` says whether that's the whole
/// story: on, off, waiting for the user's approval in System Settings, or a
/// change that didn't happen. A change the user asks for shows right away
/// (``setOn(_:)``) while the system carries it out.
///
/// ## A visit to Login Items
/// When Ruta needs approval, the user goes to Login Items & Extensions
/// through ``openLoginItemsSettings()``. Coming back always changes what
/// the UI says, so they can tell Ruta looked again: allowed
/// (``State/allowed``), or still waiting (``State/stillNeedsApproval``).
/// That's the same idea as the Snap Areas notice's visit to Desktop & Dock
/// (``SystemTilingCheck``).
///
/// ## What counts as a failure
/// The status afterwards decides. An error matters only when the status
/// shows the change didn't happen; one that left Ruta where the user wanted
/// it (the system calling it "already registered", say) isn't a failure.
/// And a status that didn't change, even though the system reported no
/// error, is one, so the switch never quietly flips back.
@Observable
public final class LaunchAtLogin {
    /// What the setting looks like to the user.
    public enum State: Hashable, Sendable {
        /// Ruta opens at login.
        case on
        /// Ruta doesn't open at login.
        case off
        /// Ruta is in the login items, but macOS won't open it until the
        /// user allows it in System Settings.
        case needsApproval
        /// The user went to Login Items to allow Ruta and came back without
        /// doing so. Said differently from ``needsApproval``, so the screen
        /// changes and the user can tell Ruta looked again.
        case stillNeedsApproval
        /// The user went to Login Items, allowed Ruta, and came back: Ruta
        /// opens at login, and the UI confirms it.
        case allowed
        /// The change the user last asked for didn't happen.
        case failed(Failure)
    }

    /// A change the user asked for that didn't happen.
    public struct Failure: Hashable, Sendable {
        /// Whether the user was turning the setting on (true) or off.
        public let wasTurningOn: Bool
        /// Why, as the system reported it. Nil when it reported no error,
        /// but its status shows the change didn't happen.
        public let error: LoginItemError?

        /// A failure turning the setting on or off, for `error`.
        public init(wasTurningOn: Bool, error: LoginItemError?) {
            self.wasTurningOn = wasTurningOn
            self.error = error
        }
    }

    /// Where Ruta stood in the login items when last read.
    public private(set) var status: LoginItemStatus
    /// The last change the user asked for, if it didn't happen. Cleared by
    /// the next change, or when the status changes on its own, since it then
    /// describes something out of date.
    public private(set) var failure: Failure?
    /// The setting the user just asked for, while the system carries it
    /// out; nil the rest of the time.
    public private(set) var requested: Bool?
    /// Whether the user has been to Login Items to allow Ruta and come back,
    /// so ``state`` says how that went. Cleared by the next change the user
    /// asks for, the next visit, and any later change in System Settings
    /// other than allowing Ruta: "still" would then describe the wrong thing.
    private var isBackFromLoginItems = false
    /// Whether the user has gone to Login Items to allow Ruta and isn't back
    /// yet. The next ``refresh()`` is their return.
    @ObservationIgnored private var isVisitingLoginItems = false

    @ObservationIgnored private let loginItem: any LoginItemManaging
    @ObservationIgnored private let logger = Logger.ruta(.loginItem)

    /// A setting backed by `loginItem`, starting from its status now.
    public init(loginItem: any LoginItemManaging) {
        self.loginItem = loginItem
        status = loginItem.status
    }

    // MARK: What the UI shows

    /// The switch: on while Ruta is in the login items (even if it awaits
    /// approval, since turning it off then removes it), or what the user
    /// just asked for while the system carries it out.
    public var isOn: Bool {
        requested ?? status.isRegistered
    }

    /// Whether a change is in progress. Asking for another meanwhile does
    /// nothing.
    public var isChanging: Bool {
        requested != nil
    }

    /// The setting as the user should see it.
    ///
    /// While a change is in progress it's what the user asked for. An error
    /// saying the user must allow Ruta in System Settings is shown as
    /// ``State/needsApproval``, the state they can act on. Back from Login
    /// Items, the same states say how the visit went:
    /// ``State/stillNeedsApproval`` or ``State/allowed``.
    public var state: State {
        if let requested {
            return requested ? .on : .off
        }
        let state = settledState
        guard isBackFromLoginItems else { return state }
        switch state {
        case .needsApproval: return .stillNeedsApproval
        case .on: return .allowed
        default: return state
        }
    }

    /// The state from the status and the last failure alone, before any
    /// visit to Login Items is taken into account.
    private var settledState: State {
        if let failure {
            return failure.error == .requiresApproval ? .needsApproval : .failed(failure)
        }
        if status == .requiresApproval {
            return .needsApproval
        }
        return status.isRegistered ? .on : .off
    }

    // MARK: Changing it

    /// Turns the setting on or off: registers or unregisters Ruta, then
    /// reads the status to see how it went.
    ///
    /// Does nothing when the switch already shows `isOn`, or while another
    /// change is in progress: the system handles one at a time, and the
    /// switch shows the change already asked for.
    public func setOn(_ isOn: Bool) {
        guard !isChanging, isOn != self.isOn else { return }
        requested = isOn
        failure = nil
        // A new change starts a new story: how an earlier visit to Login
        // Items went no longer matters.
        isBackFromLoginItems = false
        isVisitingLoginItems = false
        Task {
            await carryOut(isOn)
        }
    }

    /// Registers or unregisters Ruta, then takes the outcome from the
    /// status.
    private func carryOut(_ isOn: Bool) async {
        var error: LoginItemError?
        do {
            if isOn {
                try await loginItem.register()
            } else {
                try await loginItem.unregister()
            }
        } catch let thrown {
            error = thrown
        }
        status = loginItem.status
        failure = status.isRegistered == isOn ? nil : Failure(wasTurningOn: isOn, error: error)
        requested = nil
        logger.info(
            "Open at login \(isOn ? "on" : "off", privacy: .public) asked for; the login item is \(self.status, privacy: .public)"
        )
    }

    // MARK: Keeping current

    /// Reads the status again, in case the user changed it in System
    /// Settings.
    ///
    /// Call it when a view showing the setting appears and when Ruta
    /// becomes active. A status that changed clears ``failure``, which
    /// described how things were before. Does nothing while a change is in
    /// progress: that reads the status itself when it's done.
    ///
    /// The first refresh after ``openLoginItemsSettings()`` is the user
    /// coming back, so from then on ``state`` says how the visit went. A
    /// refresh after that keeps the outcome unless the status changed:
    /// several views refresh at the same moment, and the outcome must
    /// survive all of them. Allowing Ruta later, after a "still" line, is
    /// still the end of that visit, so it shows as ``State/allowed`` too.
    public func refresh() {
        guard !isChanging else { return }
        let latest = loginItem.status
        let isReturning = isVisitingLoginItems
        isVisitingLoginItems = false
        if latest != status {
            logger.info("The login item changed outside Ruta: now \(latest, privacy: .public)")
            status = latest
            failure = nil
            if !isReturning, latest != .enabled {
                isBackFromLoginItems = false
            }
        }
        if isReturning {
            isBackFromLoginItems = true
            logger.info("Back from Login Items; the login item is \(self.status, privacy: .public)")
        }
    }

    /// Opens System Settings at Login Items & Extensions, where the user
    /// allows Ruta when ``state`` is ``State/needsApproval``. The change
    /// arrives with the next ``refresh()``, when the user comes back.
    ///
    /// While Ruta needs approval, this is a visit to report on: the next
    /// refresh says how it went. Until then ``state`` goes back to plain
    /// ``State/needsApproval``, the instruction for what the user is doing.
    /// Keeping a "still" line instead would leave the screen unchanged when
    /// the user comes back from a second visit without allowing Ruta.
    public func openLoginItemsSettings() {
        switch state {
        case .needsApproval, .stillNeedsApproval:
            isVisitingLoginItems = true
            isBackFromLoginItems = false
        default:
            break
        }
        loginItem.openLoginItemsSettings()
    }
}
