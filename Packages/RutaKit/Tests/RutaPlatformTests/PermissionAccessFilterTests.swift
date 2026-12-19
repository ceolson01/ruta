import RutaCore
import Testing

@testable import RutaPlatform

@Suite("AccessChangeFilter")
struct AccessChangeFilterTests {
    @Test(
        "Only levels that differ from the last one reported get through",
        arguments: [
            ([.none], [.none]),
            ([.allApps, .allApps, .allApps], [.allApps]),
            ([.none, .none, .someApps, .someApps, .allApps], [.none, .someApps, .allApps]),
            ([.allApps, .someApps, .allApps, .none], [.allApps, .someApps, .allApps, .none]),
        ] as [([AccessibilityAccess], [AccessibilityAccess])]
    )
    func deduplicates(checks: [AccessibilityAccess], expectedReports: [AccessibilityAccess]) {
        var filter = AccessChangeFilter()
        let reported = checks.filter { filter.shouldReport($0) }

        #expect(reported == expectedReports)
        #expect(filter.lastReported == expectedReports.last)
    }

    @Test(
        "A filter seeded with what the listener has suppresses that level",
        arguments: [AccessibilityAccess.none, .someApps, .allApps]
    )
    func seeded(access: AccessibilityAccess) {
        var filter = AccessChangeFilter(lastReported: access)
        let sameReported = filter.shouldReport(access)
        let changeReported = filter.shouldReport(access == .allApps ? .someApps : .allApps)

        #expect(!sameReported)
        #expect(changeReported)
    }

    @Test(
        "A new filter reports its first level whatever it is",
        arguments: [AccessibilityAccess.none, .someApps, .allApps])
    func firstValue(access: AccessibilityAccess) {
        var filter = AccessChangeFilter()
        #expect(filter.lastReported == nil)

        let reported = filter.shouldReport(access)
        #expect(reported)
    }
}
