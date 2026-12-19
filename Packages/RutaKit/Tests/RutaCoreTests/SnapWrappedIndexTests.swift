import Testing

@testable import RutaCore

/// `Int.wrapped(into:)` picks the variant for both the snap and the grid
/// cycles, so repeat presses wrap the same way in both.
@Suite("Wrapped cycle index")
struct WrappedIndexTests {
    @Test(
        "Wraps into 0..<count in both directions, without overflowing",
        arguments: [
            (0, 3, 0), (2, 3, 2), (3, 3, 0), (4, 3, 1), (301, 3, 1),
            (-1, 3, 2), (-3, 3, 0), (-4, 3, 2),
            (Int.max, 3, 1), (Int.min, 3, 1),
            (7, 1, 0), (-7, 1, 0),
        ])
    func wraps(value: Int, count: Int, expected: Int) {
        #expect(value.wrapped(into: count) == expected)
    }
}
