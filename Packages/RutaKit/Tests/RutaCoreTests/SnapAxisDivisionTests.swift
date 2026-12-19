import CoreGraphics
import Testing

@testable import RutaCore

/// ``AxisDivision`` is shared by snapping and the smart grid, so these rules
/// hold for both.
@Suite("Axis division")
struct AxisDivisionTests {
    func division(_ lower: CGFloat, _ upper: CGFloat, cells: Int, gap: CGFloat) -> AxisDivision {
        AxisDivision(AxisSegment(lower: lower, upper: upper), cellCount: cells, gap: gap)
    }

    @Test("A length that divides evenly gives equal cells")
    func evenSplit() {
        let division = division(0, 100, cells: 2, gap: 8)
        #expect(division.cellLength == 46)
        #expect(division.span(of: 0..<1) == AxisSegment(lower: 0, upper: 46))
        #expect(division.span(of: 1..<2) == AxisSegment(lower: 54, upper: 100))
    }

    @Test("Edges round to whole points while every gap stays exact")
    func roundedEdges() {
        // 100 points in three cells is 33.33… each: edges land on whole points
        // and the widths differ by a point, but the cells still touch.
        let division = division(0, 100, cells: 3, gap: 0)
        #expect(division.span(of: 0..<1) == AxisSegment(lower: 0, upper: 33))
        #expect(division.span(of: 1..<2) == AxisSegment(lower: 33, upper: 67))
        #expect(division.span(of: 2..<3) == AxisSegment(lower: 67, upper: 100))
    }

    @Test("Inner edges on a half point round up")
    func halfPointEdgesRoundUp() {
        // 949 points in two cells: the shared edge is at 474.5, so the first
        // cell takes the extra point.
        let division = division(0, 949, cells: 2, gap: 0)
        #expect(division.span(of: 0..<1) == AxisSegment(lower: 0, upper: 475))
        #expect(division.span(of: 1..<2) == AxisSegment(lower: 475, upper: 949))
    }

    @Test("A span over several cells includes the gaps between them")
    func multiCellSpan() {
        let division = division(8, 1882, cells: 2, gap: 8)
        #expect(division.span(of: 0..<1) == AxisSegment(lower: 8, upper: 941))
        #expect(division.span(of: 1..<2) == AxisSegment(lower: 949, upper: 1882))
        #expect(division.span(of: 0..<2) == AxisSegment(lower: 8, upper: 1882))
    }

    @Test(
        "Fractional ends round inward, so no cell leaves the segment",
        arguments: [
            (AxisSegment(lower: 0.5, upper: 100.7), AxisSegment(lower: 1, upper: 100)),
            (AxisSegment(lower: 7.5, upper: 1504.5), AxisSegment(lower: 8, upper: 1504)),
            (AxisSegment(lower: -4.5, upper: -0.5), AxisSegment(lower: -4, upper: -1)),
        ])
    func fractionalBounds(segment: AxisSegment, whole: AxisSegment) {
        let division = AxisDivision(segment, cellCount: 1, gap: 0)
        #expect(division.bounds == whole)
        #expect(division.span(of: 0..<1) == whole)
    }

    @Test("Segments at negative coordinates round the same way as positive ones")
    func negativeCoordinates() {
        let positive = division(0, 1920, cells: 3, gap: 8)
        let negative = division(-1920, 0, cells: 3, gap: 8)
        for cell in 0..<3 {
            let shifted = negative.span(of: cell..<(cell + 1))
            let original = positive.span(of: cell..<(cell + 1))
            #expect(shifted.lower + 1920 == original.lower)
            #expect(shifted.upper + 1920 == original.upper)
        }
    }

    @Test(
        "The gap rounds to the nearest whole point, halves going up",
        arguments: [(7.6, 8.0), (8.4, 8.0), (7.5, 8.0), (0.4, 0.0), (0.0, 0.0)] as [(CGFloat, CGFloat)])
    func gapRounding(requested: CGFloat, expected: CGFloat) {
        #expect(division(0, 1000, cells: 3, gap: requested).gap == expected)
    }

    @Test("Gaps that would use up the whole segment are dropped so the cells keep their room")
    func gapsTooLarge() {
        let division = division(0, 16, cells: 3, gap: 8)
        #expect(division.gap == 0)
        #expect(division.span(of: 0..<1) == AxisSegment(lower: 0, upper: 5))
        // Just enough room keeps the gap.
        #expect(self.division(0, 17, cells: 3, gap: 8).gap == 8)
    }

    @Test("A zero-length segment gives zero-length cells rather than failing")
    func zeroLength() {
        let division = division(50, 50, cells: 3, gap: 8)
        #expect(division.span(of: 0..<3) == AxisSegment(lower: 50, upper: 50))
        #expect(division.span(of: 1..<2) == AxisSegment(lower: 50, upper: 50))
    }

    @Test(
        "Across many sizes, cells tile the segment exactly with exact gaps",
        arguments: [0, 7, 8, 13] as [CGFloat], [1, 2, 3, 4, 5, 7] as [Int])
    func tilesExactly(gap: CGFloat, cellCount: Int) {
        for length in stride(from: CGFloat(97), through: 3440, by: 37) {
            let division = division(-333.5, -333.5 + length, cells: cellCount, gap: gap)
            let spans = (0..<cellCount).map { division.span(of: $0..<($0 + 1)) }
            #expect(spans.first?.lower == division.bounds.lower)
            #expect(spans.last?.upper == division.bounds.upper)
            for (left, right) in zip(spans, spans.dropFirst()) {
                #expect(right.lower - left.upper == division.gap)
            }
            for span in spans {
                #expect(span.lower == span.lower.rounded())
                #expect(span.upper == span.upper.rounded())
                // Rounding edges moves each by at most half a point, so no
                // cell is more than a point off its exact length.
                #expect(abs(span.length - division.cellLength) <= 1)
            }
        }
    }
}
