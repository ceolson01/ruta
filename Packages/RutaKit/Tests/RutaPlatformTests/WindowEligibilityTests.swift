import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Window eligibility")
struct WindowEligibilityTests {
    static let frame = CGRect(x: 10, y: 40, width: 800, height: 600)
    static let onScreen = OnScreenWindows(frontToBack: [WindowFixtures.id(7), WindowFixtures.id(8)])

    /// An ordinary, visible document window on the current Space.
    static func standardWindow(_ change: (inout WindowAttributes) -> Void = { _ in }) -> WindowAttributes {
        var attributes = WindowAttributes(
            windowID: WindowFixtures.id(7),
            subrole: WindowAttributes.standardWindowSubrole,
            isMinimized: false,
            isFullScreen: false,
            title: "Budget.numbers",
            frame: frame
        )
        change(&attributes)
        return attributes
    }

    @Test("A standard, visible window on the current Space is eligible")
    func eligible() {
        let expected = EligibleWindow(id: WindowFixtures.id(7), title: "Budget.numbers", frame: Self.frame)
        #expect(Self.standardWindow().eligibility(onScreen: Self.onScreen) == .eligible(expected))
    }

    @Test(
        "Each failed condition makes a window ineligible, with the matching reason",
        arguments: [
            (standardWindow { $0.subrole = "AXDialog" }, WindowEligibility.Reason.notStandardWindow),
            (standardWindow { $0.subrole = "AXFloatingWindow" }, .notStandardWindow),
            (standardWindow { $0.subrole = nil }, .notStandardWindow),
            (standardWindow { $0.isMinimized = true }, .minimized),
            (standardWindow { $0.isFullScreen = true }, .fullScreen),
            (standardWindow { $0.windowID = nil }, .noWindowID),
            (standardWindow { $0.windowID = WindowFixtures.id(99) }, .notOnScreen),
            (standardWindow { $0.frame = nil }, .noFrame),
        ]
    )
    func ineligible(attributes: WindowAttributes, reason: WindowEligibility.Reason) {
        #expect(attributes.eligibility(onScreen: Self.onScreen) == .ineligible(reason))
    }

    @Test("A window failing several checks reports the most telling reason")
    func reasonPrecedence() {
        // Minimized windows are also off screen; "minimized" is the useful answer.
        let minimizedOffScreen = Self.standardWindow {
            $0.isMinimized = true
            $0.windowID = WindowFixtures.id(99)
        }
        #expect(minimizedOffScreen.eligibility(onScreen: Self.onScreen) == .ineligible(.minimized))

        // A minimized panel is still, first of all, a panel.
        let minimizedPanel = Self.standardWindow {
            $0.subrole = "AXSystemDialog"
            $0.isMinimized = true
        }
        #expect(minimizedPanel.eligibility(onScreen: Self.onScreen) == .ineligible(.notStandardWindow))
    }

    @Test("An untitled window is still eligible")
    func untitled() {
        let eligibility = Self.standardWindow { $0.title = "" }.eligibility(onScreen: Self.onScreen)
        #expect(eligibility == .eligible(EligibleWindow(id: WindowFixtures.id(7), title: "", frame: Self.frame)))
    }

    @Test("With nothing on screen, no window is eligible")
    func emptyScreen() {
        let eligibility = Self.standardWindow().eligibility(onScreen: OnScreenWindows(frontToBack: []))
        #expect(eligibility == .ineligible(.notOnScreen))
    }
}

@Suite("Failure scope")
struct WindowFailureScopeTests {
    @Test(
        "Each Accessibility failure rules out the right amount",
        arguments: [
            (AXFailure.notTrusted, AXFailure.Scope.application),
            (.appUnresponsive, .application),
            (.elementGone, .element),
            (.unsupported, .attribute),
            (.illegalArgument, .attribute),
            (.other(code: -25200), .attribute),
        ]
    )
    func scope(failure: AXFailure, expected: AXFailure.Scope) {
        #expect(failure.scope == expected)
    }
}
