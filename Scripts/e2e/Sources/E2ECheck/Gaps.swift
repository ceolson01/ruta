import Foundation

/// The gaps Ruta leaves between windows and at the screen edges.
///
/// The checks need the same numbers the app used, or every expected frame
/// would be off by the difference. They come from the user's config, with the
/// app's defaults for anything it doesn't set.
public struct Gaps: Equatable, Sendable {
    /// Between two neighbouring windows.
    public var inner: Double
    public var top: Double
    public var left: Double
    public var bottom: Double
    public var right: Double

    /// The app's defaults: no gaps anywhere (`GapOptions` in RutaCore).
    /// Keep the two in step: a gap the config leaves out, or that the app
    /// can't use, comes from here (see ``init(configData:)``).
    public static let `default` = Gaps(all: 0)

    public init(inner: Double, top: Double, left: Double, bottom: Double, right: Double) {
        self.inner = inner
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public init(all value: Double) {
        self.init(inner: value, top: value, left: value, bottom: value, right: value)
    }

    /// Reads the gaps from config file contents, falling back to the defaults
    /// where the app does (`GapOptions` in RutaCore's `ConfigDecoding.swift`):
    ///
    /// - `inner` on its own: missing, `null` or not a number gives the
    ///   default inner gap.
    /// - `screenEdge` as a whole: the app decodes it as one `EdgeInsets`, so
    ///   when it's missing, or any of its four edges is missing, `null` or not
    ///   a number, all four edges get the default, not just the bad one.
    /// - A `gaps` that isn't an object gives the defaults throughout.
    ///
    /// It decodes with `JSONDecoder`, as the app does. A `JSONSerialization`
    /// dictionary would read `true` as the number 1, which the app rejects.
    /// Keep these rules in step with the app's decoding.
    ///
    /// A file that isn't a JSON object at all gives the defaults too. The app
    /// refuses such a file outright (`ConfigCodec`) rather than reading gaps
    /// from it, so there's nothing to match, and the defaults are the best
    /// guess.
    ///
    /// The app also clamps gaps into a range; this doesn't, so a config with an
    /// out-of-range gap makes the checks fail, which is the right alarm for a
    /// config you'd want to look at anyway.
    public init(configData: Data) {
        let gaps = (try? JSONDecoder().decode(ConfigFile.self, from: configData))?.gaps
        let edge = gaps?.screenEdge
        let defaults = Gaps.default
        self.init(
            inner: gaps?.inner ?? defaults.inner,
            top: edge?.top ?? defaults.top, left: edge?.left ?? defaults.left,
            bottom: edge?.bottom ?? defaults.bottom, right: edge?.right ?? defaults.right)
    }

    /// The gaps in the config at `url`, or the defaults when there's no file.
    public static func load(from url: URL) -> Gaps {
        guard let data = try? Data(contentsOf: url) else { return .default }
        return Gaps(configData: data)
    }
}

/// The part of `config.json` the gaps come from.
///
/// Like the app's config decoding, each level is tolerant: a key that's
/// missing or unusable decodes as nil, and ``Gaps`` uses its default.
private struct ConfigFile: Decodable {
    enum CodingKeys: String, CodingKey {
        case gaps
    }

    let gaps: GapsSection?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gaps = try? container.decodeIfPresent(GapsSection.self, forKey: .gaps)
    }
}

/// The config's `gaps`: `inner` read on its own, `screenEdge` all or nothing.
private struct GapsSection: Decodable {
    enum CodingKeys: String, CodingKey {
        case inner, screenEdge
    }

    let inner: Double?
    let screenEdge: ScreenEdge?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        inner = try? container.decodeIfPresent(Double.self, forKey: .inner)
        screenEdge = try? container.decodeIfPresent(ScreenEdge.self, forKey: .screenEdge)
    }
}

/// The config's `screenEdge`, decoded strictly, as the app's `EdgeInsets` is:
/// all four edges must be numbers, or none of them is used.
private struct ScreenEdge: Decodable {
    let top: Double
    let left: Double
    let bottom: Double
    let right: Double
}
