/// A version of Ruta, such as 0.2.0, that can be compared with another.
///
/// Compared number by number, not as text, so 0.10.0 is newer than 0.9.0.
public struct AppVersion: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// The first number.
    public let major: Int
    /// The second number.
    public let minor: Int
    /// The third number.
    public let patch: Int

    /// The version `major`.`minor`.`patch`.
    public init(_ major: Int, _ minor: Int, _ patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    /// Reads "0.2.0", or a release's tag, "v0.2.0". Numbers left out count as
    /// zero, so "1.2" is 1.2.0. Anything else, such as "1.0-beta", is nil:
    /// Ruta has no such releases, and guessing could offer the wrong one.
    public init?(_ text: String) {
        let digits = text.hasPrefix("v") ? text.dropFirst() : text[...]
        let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            // `Int` alone would also take a sign.
            guard part.allSatisfy({ ("0"..."9").contains($0) }), let number = Int(part) else { return nil }
            numbers.append(number)
        }
        numbers += Array(repeating: 0, count: 3 - numbers.count)
        self.init(numbers[0], numbers[1], numbers[2])
    }

    /// The version as the user reads it, such as "0.2.0".
    public var description: String { "\(major).\(minor).\(patch)" }

    /// Whether `lhs` is older than `rhs`.
    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}
