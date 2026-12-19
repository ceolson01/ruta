import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Answering the focused-window query")
struct WindowFocusedReadingTests {
    typealias F = WindowFixtures

    @Test("A window the app reported is the answer, and so is no window")
    func read() throws {
        let window = WindowSnapshot(
            id: F.id(1), app: F.safari, title: "Inbox", frame: CGRect(x: 0, y: 0, width: 640, height: 480),
            isFocused: true)

        #expect(try FocusedWindowReading.read(window).focusedWindow() == window)
        #expect(try FocusedWindowReading.read(nil).focusedWindow() == nil)
    }

    @Test("An app that refuses Ruta is named in the error")
    func refusingApp() {
        #expect(throws: WindowQueryError.accessDenied(F.safari)) {
            try FocusedWindowReading.failed(F.safari, .notTrusted).focusedWindow()
        }
    }

    @Test(
        "Any other failure means there's no focused window to work with",
        arguments: [AXFailure.appUnresponsive, .elementGone, .unsupported, .other(code: -25200)]
    )
    func otherFailures(failure: AXFailure) throws {
        #expect(try FocusedWindowReading.failed(F.safari, failure).focusedWindow() == nil)
    }
}
