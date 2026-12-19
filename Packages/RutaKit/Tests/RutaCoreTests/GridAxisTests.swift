import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Grid axis")
struct GridAxisTests {
    @Test("A length that divides evenly gives equal cells")
    func evenSplit() {
        let axis = GridAxis(from: 0, to: 100, cellCount: 2, gap: 8)
        #expect(axis.cellLength == 46)
        #expect(axis.span(of: 0..<1) == 0...46)
        #expect(axis.span(of: 1..<2) == 54...100)
    }

    @Test("Edges round to whole points while every gap stays exact")
    func roundedEdges() {
        // 100 points in three cells is 33.33… each: edges land on whole points
        // and the widths differ by a point, but the cells still touch.
        let axis = GridAxis(from: 0, to: 100, cellCount: 3, gap: 0)
        #expect(axis.span(of: 0..<1) == 0...33)
        #expect(axis.span(of: 1..<2) == 33...67)
        #expect(axis.span(of: 2..<3) == 67...100)
    }

    @Test("A span over several cells includes the gaps between them")
    func multiCellSpan() {
        let axis = GridAxis(from: 8, to: 1882, cellCount: 2, gap: 8)
        #expect(axis.span(of: 0..<1) == 8...941)
        #expect(axis.span(of: 1..<2) == 949...1882)
        #expect(axis.span(of: 0..<2) == 8...1882)
    }

    @Test("A fractional run shrinks inward to whole points")
    func fractionalBounds() {
        let axis = GridAxis(from: 0.5, to: 100.7, cellCount: 1, gap: 0)
        #expect(axis.start == 1)
        #expect(axis.end == 100)
        #expect(axis.span(of: 0..<1) == 1...100)
    }

    @Test("Runs at negative coordinates round the same way as positive ones")
    func negativeCoordinates() {
        let positive = GridAxis(from: 0, to: 1920, cellCount: 3, gap: 8)
        let negative = GridAxis(from: -1920, to: 0, cellCount: 3, gap: 8)
        for cell in 0..<3 {
            let shifted = negative.span(of: cell..<(cell + 1))
            let original = positive.span(of: cell..<(cell + 1))
            #expect(shifted.lowerBound + 1920 == original.lowerBound)
            #expect(shifted.upperBound + 1920 == original.upperBound)
        }
    }

    @Test(
        "Gaps are rounded to whole points; negative or invalid gaps are zero",
        arguments: [
            (7.6, 8.0), (8.4, 8.0), (0.0, 0.0), (-8.0, 0.0), (.nan, 0.0), (.infinity, 0.0),
        ] as [(CGFloat, CGFloat)])
    func gapRounding(requested: CGFloat, expected: CGFloat) {
        #expect(GridAxis(from: 0, to: 1000, cellCount: 3, gap: requested).gap == expected)
    }

    @Test("Gaps that would use up the whole run are dropped so the cells keep their room")
    func gapsTooLarge() {
        let axis = GridAxis(from: 0, to: 16, cellCount: 3, gap: 8)
        #expect(axis.gap == 0)
        #expect(axis.cellLength > 0)
        // Just enough room keeps the gap.
        #expect(GridAxis(from: 0, to: 17, cellCount: 3, gap: 8).gap == 8)
    }

    @Test("A zero-length run gives zero-length cells rather than failing")
    func zeroLength() {
        let axis = GridAxis(from: 50, to: 50, cellCount: 3, gap: 8)
        #expect(axis.span(of: 0..<3) == 50...50)
        #expect(axis.span(of: 1..<2) == 50...50)
    }

    @Test(
        "Across many sizes, cells tile the run exactly with exact gaps",
        arguments: [0, 7, 8, 13] as [CGFloat], [1, 2, 3, 4, 5, 7] as [Int])
    func tilesExactly(gap: CGFloat, cellCount: Int) {
        for length in stride(from: CGFloat(97), through: 3440, by: 37) {
            let axis = GridAxis(from: -333, to: -333 + length, cellCount: cellCount, gap: gap)
            let spans = (0..<cellCount).map { axis.span(of: $0..<($0 + 1)) }
            #expect(spans.first?.lowerBound == axis.start)
            #expect(spans.last?.upperBound == axis.end)
            for (left, right) in zip(spans, spans.dropFirst()) {
                #expect(right.lowerBound - left.upperBound == axis.gap)
            }
            for span in spans {
                #expect(span.lowerBound == span.lowerBound.rounded())
                #expect(span.upperBound == span.upperBound.rounded())
                // Rounding edges moves each by at most half a point, so no
                // cell is more than a point off its exact length.
                #expect(abs((span.upperBound - span.lowerBound) - axis.cellLength) <= 1)
            }
        }
    }
}
