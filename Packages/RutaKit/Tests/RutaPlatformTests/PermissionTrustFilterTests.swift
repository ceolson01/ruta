import Testing

@testable import RutaPlatform

@Suite("TrustChangeFilter")
struct TrustChangeFilterTests {
    @Test(
        "Only values that differ from the last one reported get through",
        arguments: [
            ([false], [false]),
            ([true, true, true], [true]),
            ([false, false, true, true, false], [false, true, false]),
            ([true, false, true, false], [true, false, true, false]),
        ]
    )
    func deduplicates(checks: [Bool], expectedReports: [Bool]) {
        var filter = TrustChangeFilter()
        let reported = checks.filter { filter.shouldReport($0) }

        #expect(reported == expectedReports)
        #expect(filter.lastReported == expectedReports.last)
    }

    @Test("A filter seeded with what the listener has suppresses that value", arguments: [false, true])
    func seeded(value: Bool) {
        var filter = TrustChangeFilter(lastReported: value)
        let sameReported = filter.shouldReport(value)
        let changeReported = filter.shouldReport(!value)

        #expect(!sameReported)
        #expect(changeReported)
    }

    @Test("A new filter reports its first value whatever it is", arguments: [false, true])
    func firstValue(value: Bool) {
        var filter = TrustChangeFilter()
        #expect(filter.lastReported == nil)

        let reported = filter.shouldReport(value)
        #expect(reported)
    }
}
