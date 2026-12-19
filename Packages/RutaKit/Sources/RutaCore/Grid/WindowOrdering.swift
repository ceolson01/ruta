/// Decides which window fills which grid slot, following a
/// ``WindowOrderingPolicy``.
///
/// Every policy starts from ``ReadingOrder``, which is fully deterministic, so
/// the same windows always get the same order however the system listed them.
struct WindowOrdering: Sendable {
    /// How windows are ordered, apart from the focused window.
    let policy: WindowOrderingPolicy
    /// Bundle identifiers whose windows come first, in this order: a saved
    /// group's apps, or apps picked on the fly.
    let appOrder: [String]
    /// Whether the focused window goes first whatever the policy says.
    let putsFocusedWindowFirst: Bool

    /// The ordering for a grid with `options`.
    ///
    /// Under ``UnevenStrategy/focusedLarger`` the focused window always takes
    /// slot 0, even with ``WindowOrderingPolicy/readingOrder``: the large slot
    /// is meant for the window you're working in.
    init(options: GridOptions, appOrder: [String]) {
        policy = options.ordering
        self.appOrder = appOrder
        putsFocusedWindowFirst = options.ordering == .focusedFirstThenApp || options.unevenStrategy == .focusedLarger
    }

    /// `windows` in slot order.
    func ordered(_ windows: [WindowSnapshot]) -> [WindowSnapshot] {
        let readingOrder = ReadingOrder.sorted(windows)
        let policyOrder =
            switch policy {
            case .readingOrder: readingOrder
            case .focusedFirstThenApp: groupedByApp(readingOrder)
            }
        // If several windows claim focus (it shouldn't happen), the first in
        // reading order wins, so the result still doesn't depend on input order.
        guard putsFocusedWindowFirst, let focused = readingOrder.first(where: \.isFocused) else {
            return policyOrder
        }
        return [focused] + policyOrder.filter { $0.id != focused.id }
    }

    /// Windows grouped by app, keeping reading order within each app.
    ///
    /// Apps named in ``appOrder`` come first, in that order. The rest follow
    /// in the order their first window appears in `readingOrder`. That order
    /// includes the focused window, so once the focused window moves to the
    /// front, its app's other windows follow it closely rather than being
    /// pushed behind apps that merely sit higher on the screen.
    private func groupedByApp(_ readingOrder: [WindowSnapshot]) -> [WindowSnapshot] {
        var listedRank: [String: Int] = [:]
        for (rank, bundleID) in appOrder.enumerated() where listedRank[bundleID] == nil {
            listedRank[bundleID] = rank
        }
        let unlistedRank = appOrder.count

        // Each window's sort key: its app's rank in `appOrder`, then its app's
        // first appearance, then its own reading position. The last part is
        // unique, so the order is total and doesn't rely on a stable sort.
        var firstAppearance: [AppKey: Int] = [:]
        let keyed = readingOrder.enumerated().map { index, window in
            let app = AppKey(window.app)
            let appearance = firstAppearance[app, default: index]
            firstAppearance[app] = appearance
            let rank = window.app.bundleID.flatMap { listedRank[$0] } ?? unlistedRank
            return (key: (rank, appearance, index), window: window)
        }
        return keyed.sorted { $0.key < $1.key }.map(\.window)
    }
}

/// Which app a window belongs to, for grouping.
///
/// Apps are grouped by bundle identifier, so two running copies of the same
/// app count as one app, as a person would see it. An app without a bundle
/// (a bare executable) falls back to its process.
private enum AppKey: Hashable {
    case bundle(String)
    case process(ProcessID)

    init(_ app: RunningApplication) {
        if let bundleID = app.bundleID {
            self = .bundle(bundleID)
        } else {
            self = .process(app.pid)
        }
    }
}
