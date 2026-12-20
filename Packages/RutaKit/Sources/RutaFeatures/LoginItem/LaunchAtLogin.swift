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
    /// ``State/needsApproval``, the state they can act on.
    public var state: State {
        if let requested {
            return requested ? .on : .off
        }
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
    public func refresh() {
        guard !isChanging else { return }
        let latest = loginItem.status
        guard latest != status else { return }
        logger.info("The login item changed outside Ruta: now \(latest, privacy: .public)")
        status = latest
        failure = nil
    }

    /// Opens System Settings at Login Items & Extensions, where the user
    /// allows Ruta when ``state`` is ``State/needsApproval``. The change
    /// arrives with the next ``refresh()``, when the user comes back.
    public func openLoginItemsSettings() {
        loginItem.openLoginItemsSettings()
    }
}
