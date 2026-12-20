import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Window survey: what the debug dump says Ruta skipped")
struct WindowSurveyTests {
    typealias F = WindowFixtures

    static let frame = CGRect(x: 10, y: 40, width: 800, height: 600)
    /// Front to back: 3 (Terminal), 1 (Safari), 2 (Safari).
    let stacking = OnScreenWindows(frontToBack: [F.id(3), F.id(1), F.id(2)])

    /// An ordinary, visible document window on the current Space, changed
    /// as the test says.
    static func attributes(_ change: (inout WindowAttributes) -> Void = { _ in }) -> WindowAttributes {
        var attributes = WindowAttributes(
            windowID: F.id(1), subrole: WindowAttributes.standardWindowSubrole, isMinimized: false,
            isFullScreen: false, title: "Budget.numbers", frame: frame)
        change(&attributes)
        return attributes
    }

    static func skipped(
        _ raw: UInt32, of app: RunningApplication, title: String = "", _ reason: SkippedWindow.Reason
    ) -> SkippedWindow {
        SkippedWindow(app: app, id: F.id(raw), title: title, reason: reason)
    }

    // MARK: Reasons

    @Test(
        "Each failed eligibility check is skipped with the matching reason",
        arguments: [
            (attributes { $0.subrole = "AXDialog" }, SkippedWindow.Reason.notStandardWindow),
            (attributes { $0.isMinimized = true }, .minimized),
            (attributes { $0.isFullScreen = true }, .fullScreen),
            (attributes { $0.windowID = nil }, .noWindowID),
            (attributes { $0.windowID = F.id(99) }, .notOnScreen),
            (attributes { $0.frame = nil }, .noFrame),
        ]
    )
    func reasons(attributes: WindowAttributes, reason: SkippedWindow.Reason) {
        guard case .ineligible(let ineligible) = attributes.eligibility(onScreen: stacking) else {
            Issue.record("Expected the window to be ineligible")
            return
        }
        let skipped = SkippedWindow(attributes, of: F.safari, ineligibleBecause: ineligible)
        #expect(skipped.reason == reason)
    }

    @Test("A skipped window keeps its app, number and title, so the dump can name it")
    func carriesIdentity() {
        let minimized = Self.attributes { $0.isMinimized = true }
        let skipped = SkippedWindow(minimized, of: F.safari, ineligibleBecause: .minimized)
        #expect(skipped == SkippedWindow(app: F.safari, id: F.id(1), title: "Budget.numbers", reason: .minimized))

        // Without a number, the title is all there is to go on.
        let numberless = Self.attributes { $0.windowID = nil }
        let unnumbered = SkippedWindow(numberless, of: F.safari, ineligibleBecause: .noWindowID)
        #expect(unnumbered.id == nil)
        #expect(unnumbered.title == "Budget.numbers")
    }

    @Test("A window that couldn't be read has only its app and the failure")
    func unreadable() {
        let skipped = SkippedWindow(unreadable: .elementGone, of: F.terminal)
        #expect(skipped == SkippedWindow(app: F.terminal, id: nil, title: nil, reason: .unreadable(.elementGone)))
    }

    // MARK: Merging the readings

    @Test("Skipped windows are collected app by app, and the eligible ones are what a query returns")
    func collectsSkippedWindows() {
        let safariSkipped = [
            Self.skipped(5, of: F.safari, title: "Downloads", .minimized),
            Self.skipped(6, of: F.safari, .notOnScreen),
        ]
        let terminalSkipped = [SkippedWindow(unreadable: .elementGone, of: F.terminal)]
        let readings: [ApplicationWindows] = [
            .read(F.safari, windows: [F.window(1), F.window(2)], focusedWindowID: F.id(2), skipped: safariSkipped),
            .read(F.terminal, windows: [F.window(3)], focusedWindowID: nil, skipped: terminalSkipped),
        ]

        let survey = WindowQueryMerge.survey(from: readings, hidden: [], stackedBy: stacking)

        #expect(survey.windows == WindowQueryMerge.snapshots(from: readings, stackedBy: stacking))
        #expect(survey.windows.map(\.id) == [F.id(3), F.id(1), F.id(2)])
        #expect(survey.skippedWindows == safariSkipped + terminalSkipped)
        #expect(survey.skippedApps.isEmpty)
    }

    @Test(
        "An app that couldn't be read is a skipped app, with the failure",
        arguments: [AXFailure.notTrusted, .appUnresponsive, .elementGone]
    )
    func unreadableApp(failure: AXFailure) {
        let readings: [ApplicationWindows] = [
            .failed(F.notes, failure),
            .read(F.safari, windows: [F.window(1)], focusedWindowID: nil),
        ]

        let survey = WindowQueryMerge.survey(from: readings, hidden: [], stackedBy: stacking)

        #expect(survey.skippedApps == [SkippedApplication(app: F.notes, reason: .unreadable(failure))])
        #expect(survey.windows.map(\.id) == [F.id(1)])
        #expect(survey.skippedWindows.isEmpty)
    }

    @Test("Hidden apps are listed first, then apps that couldn't be read")
    func hiddenApps() {
        let readings: [ApplicationWindows] = [.failed(F.terminal, .appUnresponsive)]

        let survey = WindowQueryMerge.survey(from: readings, hidden: [F.notes], stackedBy: stacking)

        #expect(
            survey.skippedApps == [
                SkippedApplication(app: F.notes, reason: .hidden),
                SkippedApplication(app: F.terminal, reason: .unreadable(.appUnresponsive)),
            ])
    }

    @Test("Nothing read, nothing skipped")
    func empty() {
        let survey = WindowQueryMerge.survey(from: [], hidden: [], stackedBy: stacking)
        #expect(survey == WindowSurvey(windows: [], skippedWindows: [], skippedApps: []))
    }
}
