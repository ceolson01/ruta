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
    /// Keep the two in step: a config that leaves out a gap gets this one.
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
    /// for a key that's missing or isn't a number.
    ///
    /// The app also clamps gaps into a range; this doesn't, so a config with an
    /// out-of-range gap makes the checks fail, which is the right alarm for a
    /// config you'd want to look at anyway.
    public init(configData: Data) {
        let root = try? JSONSerialization.jsonObject(with: configData) as? [String: Any]
        let gaps = root?["gaps"] as? [String: Any]
        let edge = gaps?["screenEdge"] as? [String: Any]
        func number(_ dictionary: [String: Any]?, _ key: String) -> Double {
            (dictionary?[key] as? Double) ?? Gaps.default.inner
        }
        self.init(
            inner: number(gaps, "inner"),
            top: number(edge, "top"), left: number(edge, "left"),
            bottom: number(edge, "bottom"), right: number(edge, "right"))
    }

    /// The gaps in the config at `url`, or the defaults when there's no file.
    public static func load(from url: URL) -> Gaps {
        guard let data = try? Data(contentsOf: url) else { return .default }
        return Gaps(configData: data)
    }
}
