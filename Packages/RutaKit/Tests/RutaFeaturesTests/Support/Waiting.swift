import Observation

/// Suspends until `condition` holds.
///
/// `condition` reads observable state (``Observation``), and is checked again
/// only when that state changes, so waiting is driven by the change itself
/// rather than by sleeping and re-checking. Suites using it set a time limit,
/// so a condition that never holds fails the test instead of hanging.
func waitUntil(_ condition: @escaping @MainActor @Sendable () -> Bool) async {
    for await isMet in Observations({ condition() }) where isMet {
        return
    }
}
