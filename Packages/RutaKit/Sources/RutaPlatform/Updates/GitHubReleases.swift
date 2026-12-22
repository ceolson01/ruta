import Foundation
import RutaCore
import os

private let logger = Logger.ruta(.updates)

/// Ruta's ``ReleaseProviding``: the newest release on GitHub.
///
/// The request says nothing about the user or their Mac: see
/// `URLSession.updates`.
public struct GitHubReleases: ReleaseProviding {
    /// The name of the archive in each release. The installer script and the
    /// website link to it by this name too.
    static let archiveName = "Ruta.zip"

    private let feed: URL?

    /// - Parameter feed: The address of a repository's newest release in
    ///   GitHub's API, `https://api.github.com/repos/…/releases/latest`. A
    ///   build without one finds no releases.
    public init(feed: URL?) {
        self.feed = feed
    }

    /// Asks GitHub for the newest release.
    @concurrent
    public func latestRelease() async throws(UpdateError) -> AppRelease {
        guard let feed else {
            logger.fault("This build doesn't say where its releases are")
            throw .unreachable
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.updates.data(from: feed)
        } catch {
            logger.error("No answer from GitHub: \(error, privacy: .public)")
            throw .unreachable
        }
        guard response.isSuccess else { throw .unexpectedAnswer }
        return try Self.release(from: data)
    }

    /// Reads GitHub's description of a release.
    static func release(from data: Data) throws(UpdateError) -> AppRelease {
        guard
            let answer = try? JSONDecoder().decode(Answer.self, from: data),
            let version = AppVersion(answer.tag),
            let archive = answer.assets.first(where: { $0.name == archiveName })
        else { throw .unexpectedAnswer }
        return AppRelease(version: version, archiveURL: archive.url, notesURL: answer.page)
    }

    /// The parts of GitHub's answer Ruta uses.
    private struct Answer: Decodable {
        struct Asset: Decodable {
            let name: String
            let url: URL

            enum CodingKeys: String, CodingKey {
                case name
                case url = "browser_download_url"
            }
        }

        let tag: String
        let page: URL
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tag = "tag_name"
            case page = "html_url"
            case assets
        }
    }
}

extension URLSession {
    /// For update requests: keeps no cookies, cache or history on disk, and
    /// replaces the two headers that would describe the Mac. By default one
    /// has the versions of Ruta and macOS, and the other the user's languages.
    /// GitHub refuses requests that don't name the app at all.
    static let updates: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = ["User-Agent": "Ruta", "Accept-Language": "en"]
        return URLSession(configuration: configuration)
    }()
}

extension URLResponse {
    /// Whether the server sent what was asked for. Something other than a web
    /// server, such as a file in a test, has no status to check.
    var isSuccess: Bool {
        guard let http = self as? HTTPURLResponse else { return true }
        return http.statusCode == 200
    }
}
