import Testing

@testable import RutaPlatform

// Tests for RutaPlatform's pure helpers: logic factored out of the adapters so
// it can run without Accessibility permission, a display, or Xcode.
@Suite("RutaPlatform")
struct RutaPlatformPlaceholderTests {
    @Test("The module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
