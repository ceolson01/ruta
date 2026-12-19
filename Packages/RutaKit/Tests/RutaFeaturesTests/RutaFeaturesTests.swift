import Testing

@testable import RutaFeatures

// Wave 2 adds the use-case tests here, run against in-memory fakes of the
// RutaCore ports. This placeholder keeps the test target building until then.
@Suite("RutaFeatures")
struct RutaFeaturesPlaceholderTests {
    @Test("The module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
