import Testing

@testable import RutaCore

@Suite("App version")
struct AppVersionTests {
    @Test(
        "Reads versions and release tags",
        arguments: [
            ("0.2.0", AppVersion(0, 2, 0)),
            ("v0.2.0", AppVersion(0, 2, 0)),
            ("1.2", AppVersion(1, 2, 0)),
            ("27", AppVersion(27, 0, 0)),
        ])
    func reads(text: String, version: AppVersion) {
        #expect(AppVersion(text) == version)
    }

    @Test(
        "Refuses anything else",
        arguments: ["", "v", "1.", ".1", "1..2", "1.2.3.4", "1.0-beta", "-1.0", "+1.0", "vv1", "1.２", "latest"])
    func refuses(text: String) {
        #expect(AppVersion(text) == nil)
    }

    @Test("Compares number by number, not as text")
    func compares() {
        let ascending = [AppVersion(0, 2, 0), AppVersion(0, 9, 9), AppVersion(0, 10, 0), AppVersion(1, 0, 0)]
        #expect(ascending.shuffled().sorted() == ascending)
        #expect(!(AppVersion(1, 0, 0) < AppVersion(1, 0, 0)))
    }

    @Test("Reads as three numbers")
    func describes() {
        #expect(AppVersion("v1.2")?.description == "1.2.0")
    }
}
