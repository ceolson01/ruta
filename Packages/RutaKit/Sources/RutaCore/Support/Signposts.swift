import os

/// Signposts: marks around Ruta's work that Instruments draws on a timeline,
/// so a recording shows how long each piece took and where the time went.
///
/// An interval opens where a piece of work starts and closes where it ends,
/// with a short message at each end (which command, which app, how it went).
/// `make profile` records them with a Time Profiler run; see the README's
/// "Performance" section.
///
/// Two levels:
/// - ``rutaPointsOfInterest``: the work the user feels. One interval per
///   command, drop or size restore, from the moment it's queued until it's
///   done, and one per drag. Instruments' Points of Interest track shows these
///   by default.
/// - ``ruta(_:)``: the steps inside that work, filed under the area's log
///   category: one app's windows read or moved (`ax`), a notification from an
///   app (`events`), a mouse event (`input`). The os_signpost instrument shows
///   these.
///
/// Signposts cost next to nothing while nothing records them, so they stay in
/// Release builds too. Like log messages, their values are redacted unless
/// marked `privacy: .public`: never put a window title in one.
extension OSSignposter {
    /// For the work the user feels: see "Two levels" above.
    public static let rutaPointsOfInterest = OSSignposter(subsystem: Logger.rutaSubsystem, category: .pointsOfInterest)

    /// For the steps inside that work, filed under `category`, the same
    /// subsystem and category as ``os/Logger/ruta(_:)``'s messages.
    public static func ruta(_ category: LogCategory) -> OSSignposter {
        OSSignposter(logger: .ruta(category))
    }

    /// Runs `work` inside an interval named `name`, which opens with
    /// `detail` and closes with `summary` of what `work` returned.
    ///
    /// Like Apple's `withIntervalSignpost`, but the closing message can say
    /// how the work went ("3 eligible, 1 skipped", "failed: timed out"),
    /// which is what makes a slow interval explain itself.
    ///
    /// Both messages are public, so never put a window title in either. And
    /// both are made only while something records signposts: `detail` and
    /// `summary` aren't called otherwise.
    ///
    /// Only for work that doesn't suspend. Work that spans an `await` opens
    /// and closes its interval itself, with an ID of its own from
    /// `makeSignpostID()`, as the command dispatcher does for each job.
    @discardableResult
    public func withInterval<Result>(
        _ name: StaticString, _ detail: @autoclosure @escaping () -> String, around work: () -> Result,
        summary: @escaping (Result) -> String
    ) -> Result {
        let interval = beginInterval(name, id: makeSignpostID(), "\(detail(), privacy: .public)")
        let result = work()
        endInterval(name, interval, "\(summary(result), privacy: .public)")
        return result
    }
}
