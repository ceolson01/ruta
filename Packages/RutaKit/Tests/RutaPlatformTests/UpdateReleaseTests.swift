import Foundation
import RutaCore
import Testing

@testable import RutaPlatform

@Suite("GitHub releases")
struct UpdateReleaseTests {
    /// GitHub's answer, cut down to the shape that matters, with some of the
    /// fields Ruta ignores.
    private static func answer(tag: String = "v0.2.0", asset: String = "Ruta.zip") -> Data {
        Data(
            """
            {"id": 1, "tag_name": "\(tag)", "html_url": "https://example.com/notes", "draft": false,
             "assets": [
                {"name": "Other.txt", "size": 1, "browser_download_url": "https://example.com/Other.txt"},
                {"name": "\(asset)", "size": 2, "browser_download_url": "https://example.com/Ruta.zip"}]}
            """.utf8)
    }

    @Test("Reads the version, the archive and the notes")
    func reads() throws {
        let release = try GitHubReleases.release(from: Self.answer())
        #expect(release.version == AppVersion(0, 2, 0))
        #expect(release.archiveURL.absoluteString == "https://example.com/Ruta.zip")
        #expect(release.notesURL.absoluteString == "https://example.com/notes")
    }

    @Test(
        "Refuses an answer that isn't a usable release",
        arguments: [
            answer(tag: "nightly"), answer(asset: "Ruta.dmg"), Data(#"{"message": "Not Found"}"#.utf8), Data(),
        ])
    func refuses(answer: Data) {
        #expect(throws: UpdateError.unexpectedAnswer) { try GitHubReleases.release(from: answer) }
    }

    @Test("Says when there's no answer at all")
    func unreachable() async {
        let releases = GitHubReleases(feed: URL(filePath: "/no/such/feed.json"))
        await #expect(throws: UpdateError.unreachable) { try await releases.latestRelease() }
    }
}
