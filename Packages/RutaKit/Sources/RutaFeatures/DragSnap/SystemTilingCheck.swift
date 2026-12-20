import RutaCore

/// Where the user is with turning off macOS's own drag-to-tile, for the
/// notice in Snap Areas settings: which switches still clash with Ruta's
/// snap areas, and how that changed since the user went to System Settings
/// to turn them off.
///
/// A pure value. The app reads macOS's switches and passes them to
/// ``update(enabled:)`` whenever the user may have changed them: when the
/// settings appear, and whenever Ruta becomes the active app again, which is
/// how the user comes back from System Settings.
///
/// Coming back always changes what the notice says, so the user can tell
/// their change was seen: all set, one more to go, or still on.
public struct SystemTilingCheck: Hashable, Sendable {
    /// What the notice says.
    public enum Stage: Hashable, Sendable {
        /// These switches tile the same drags Ruta snaps.
        case clashing([SystemTilingSetting])
        /// The user went to System Settings and came back with these still
        /// on, the same as before.
        case stillOn([SystemTilingSetting])
        /// The user turned some off in System Settings; these are still on.
        case partlyOff([SystemTilingSetting])
        /// The user went to System Settings, and every switch that clashed
        /// is off now.
        case allOff
    }

    /// The switches that are on; nil until first read.
    private var enabled: Set<SystemTilingSetting>?
    /// What clashed when the user last left for System Settings, once
    /// they're back: what the notice compares with.
    private var lastVisit: [SystemTilingSetting]?
    /// What clashed when the user left for System Settings, while they're
    /// still there. Until they're back, the notice says what it said.
    private var visitUnderWay: [SystemTilingSetting]?

    /// A check that hasn't read macOS's switches yet, and shows nothing.
    public init() {}

    /// Whether macOS's switches have been read yet.
    ///
    /// Until the first read there's no notice, and the notice the first read
    /// brings isn't a change the user made: the app tells VoiceOver only
    /// about the changes after it (the user turning on a zone, or coming back
    /// from System Settings).
    public var hasRead: Bool {
        enabled != nil
    }

    /// Takes the switches macOS has on now.
    public mutating func update(enabled: Set<SystemTilingSetting>) {
        self.enabled = enabled
        if let visitUnderWay {
            lastVisit = visitUnderWay
            self.visitUnderWay = nil
        }
    }

    /// Notes that the user is going to System Settings to turn off what
    /// clashes with `snapAreas` now.
    public mutating func openingSystemSettings(for snapAreas: SnapAreaOptions) {
        visitUnderWay = snapAreas.clashes(with: enabled ?? [])
    }

    /// What the notice says for `snapAreas`; nil for no notice, as while
    /// snap areas are off: then nothing of Ruta's clashes.
    public func stage(for snapAreas: SnapAreaOptions) -> Stage? {
        guard let enabled, snapAreas.isEnabled else { return nil }
        let clashes = snapAreas.clashes(with: enabled)
        guard let lastVisit else {
            return clashes.isEmpty ? nil : .clashing(clashes)
        }
        if clashes.isEmpty {
            return .allOff
        }
        if clashes == lastVisit {
            return .stillOn(clashes)
        }
        // Fewer than before: some were turned off. Otherwise something else
        // changed (a zone turned on in Ruta, say), and it's a fresh clash.
        return Set(clashes).isStrictSubset(of: lastVisit) ? .partlyOff(clashes) : .clashing(clashes)
    }
}
