import Foundation
import Testing

@testable import RutaPlatform

/// Each test feeds the filter the contents a store reads after a series of
/// file events, and checks which of those reads it reports.
@Suite("ConfigChangeFilter")
struct ConfigStoreChangeFilterTests {
    private let original = Data(configText(maxColumns: 4).utf8)
    private let edited = Data(configText(maxColumns: 6).utf8)
    private let empty = Data()

    @Test("Content the store loaded or saved is not reported")
    func ownContent() {
        var filter = ConfigChangeFilter()
        filter.remember(original)
        let answers = [original, original].map { filter.shouldReport($0) }
        #expect(answers == [false, false])
    }

    @Test("A change is reported once, and so is changing it back")
    func changeReportedOnce() {
        var filter = ConfigChangeFilter()
        filter.remember(original)
        let answers = [edited, edited, original].map { filter.shouldReport($0) }
        #expect(answers == [true, false, true])
    }

    @Test("Before the store loads or saves, content becomes the baseline instead of a change")
    func noBaselineYet() {
        var filter = ConfigChangeFilter()
        let answers = [original, original, edited].map { filter.shouldReport($0) }
        #expect(answers == [false, false, true])
    }

    @Test("After a load finds no file, any content is a change")
    func loadFoundNothing() {
        var filter = ConfigChangeFilter()
        filter.remember(nil)
        let answers = [original].map { filter.shouldReport($0) }
        #expect(answers == [true])
    }

    @Test("An empty file is a write in progress: not reported and not remembered")
    func emptyFile() {
        var filter = ConfigChangeFilter()
        filter.remember(original)
        // An in-place rewrite of the same content, then one of new content.
        let answers = [empty, original, empty, edited].map { filter.shouldReport($0) }
        #expect(answers == [false, false, false, true])
    }
}
