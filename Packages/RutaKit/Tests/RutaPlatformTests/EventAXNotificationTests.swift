import Testing

@testable import RutaPlatform

@Suite("AXNotification")
struct AXNotificationTests {
    @Test(
        "Each case uses Accessibility's notification name",
        arguments: [
            (AXNotification.windowCreated, "AXWindowCreated"),
            (.focusedWindowChanged, "AXFocusedWindowChanged"),
            (.elementDestroyed, "AXUIElementDestroyed"),
            (.windowMoved, "AXWindowMoved"),
            (.windowResized, "AXWindowResized"),
            (.windowMiniaturized, "AXWindowMiniaturized"),
            (.windowDeminiaturized, "AXWindowDeminiaturized"),
        ]
    )
    func names(notification: AXNotification, name: String) {
        #expect(notification.name == name)
        #expect(AXNotification(name: name) == notification)
    }

    @Test("Names Ruta doesn't observe aren't recognized", arguments: ["AXTitleChanged", "AXWindowcreated", ""])
    func unknownNames(name: String) {
        #expect(AXNotification(name: name) == nil)
    }

    @Test("Every notification is registered either on the app or on each window, never both")
    func levelsPartitionTheCases() {
        let applicationLevel = Set(AXNotification.applicationLevel)
        let windowLevel = Set(AXNotification.windowLevel)

        #expect(applicationLevel == [.windowCreated, .focusedWindowChanged])
        #expect(applicationLevel.isDisjoint(with: windowLevel))
        #expect(applicationLevel.union(windowLevel) == Set(AXNotification.allCases))
        #expect(AXNotification.windowLevel.count == windowLevel.count, "No duplicates")
    }
}
