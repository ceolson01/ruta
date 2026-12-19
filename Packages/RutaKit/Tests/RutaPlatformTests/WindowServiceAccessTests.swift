import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

extension AccessibilityTrustAPI {
    /// A permission that always reports `access` and never prompts.
    static func fixed(_ access: AccessibilityAccess) -> AccessibilityTrustAPI {
        AccessibilityTrustAPI(access: { access }, prompt: {})
    }
}

/// How ``AXWindowService`` reacts to each Accessibility access level.
///
/// These calls stop before any Accessibility request: either the access
/// check refuses them, or there's nothing to ask an app (no apps selected, a
/// window the window server doesn't know). So they run without permission.
@Suite("AXWindowService: Accessibility access")
struct WindowServiceAccessTests {
    /// A window number no real window has.
    let unknownWindow = WindowID(rawValue: .max)
    let frame = CGRect(x: 0, y: 0, width: 800, height: 600)

    @Test("Without any access, both queries throw accessibilityNotTrusted")
    func noAccessQueries() async {
        let service = AXWindowService(trustAPI: .fixed(.none))

        await #expect(throws: WindowQueryError.accessibilityNotTrusted) {
            try await service.focusedWindow()
        }
        await #expect(throws: WindowQueryError.accessibilityNotTrusted) {
            try await service.eligibleWindows(ownedBy: [])
        }
    }

    @Test("Without any access, every window of a plan fails as not permitted")
    func noAccessApply() async {
        let service = AXWindowService(trustAPI: .fixed(.none))

        let report = await service.apply(LayoutPlan([Placement(windowID: unknownWindow, frame: frame)]))

        #expect(report.outcomes == [unknownWindow: .failed(.notPermitted)])
    }

    @Test(
        "With access for some apps or all, a query isn't refused up front",
        arguments: [AccessibilityAccess.someApps, .allApps]
    )
    func grantedQuery(access: AccessibilityAccess) async throws {
        let service = AXWindowService(trustAPI: .fixed(access))

        // No apps selected, so the query goes ahead and finds nothing to read.
        #expect(try await service.eligibleWindows(ownedBy: []) == [])
    }

    @Test(
        "With access for some apps or all, a plan is tried window by window",
        arguments: [AccessibilityAccess.someApps, .allApps]
    )
    func grantedApply(access: AccessibilityAccess) async {
        let service = AXWindowService(trustAPI: .fixed(access))

        let report = await service.apply(LayoutPlan([Placement(windowID: unknownWindow, frame: frame)]))

        // The window's own outcome, not a blanket "not permitted".
        #expect(report.outcomes == [unknownWindow: .failed(.windowGone)])
    }
}
