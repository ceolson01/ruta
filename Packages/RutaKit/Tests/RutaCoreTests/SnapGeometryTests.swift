import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap geometry: gap-aware slices")
struct AxisSliceTests {
    let segment = AxisSegment(lower: 100, length: 1000)

    @Test("The whole slice is the whole segment, whatever the gap")
    func whole() {
        #expect(segment.slice(.whole, gap: 8) == segment)
    }

    @Test("Two halves fill the segment with exactly one gap between them")
    func halves() {
        let first = segment.slice(AxisSlice(fraction: .half, anchor: .leading), gap: 8)
        let second = segment.slice(AxisSlice(fraction: .half, anchor: .trailing), gap: 8)
        #expect(first == AxisSegment(lower: 100, upper: 596))
        #expect(second == AxisSegment(lower: 604, upper: 1100))
    }

    @Test("Three thirds fill the segment with a gap between each pair")
    func thirds() {
        let segment = AxisSegment(lower: 0, length: 916)
        let first = segment.slice(AxisSlice(fraction: .third, anchor: .leading), gap: 8)
        let center = segment.slice(AxisSlice(fraction: .third, anchor: .center), gap: 8)
        let last = segment.slice(AxisSlice(fraction: .third, anchor: .trailing), gap: 8)
        #expect(first == AxisSegment(lower: 0, upper: 300))
        #expect(center == AxisSegment(lower: 308, upper: 608))
        #expect(last == AxisSegment(lower: 616, upper: 916))
    }

    @Test("Two-thirds covers two cells and the gap between them")
    func twoThirds() {
        let segment = AxisSegment(lower: 0, length: 916)
        let leading = segment.slice(AxisSlice(fraction: .twoThirds, anchor: .leading), gap: 8)
        let trailing = segment.slice(AxisSlice(fraction: .twoThirds, anchor: .trailing), gap: 8)
        #expect(leading == AxisSegment(lower: 0, upper: 608))
        #expect(trailing == AxisSegment(lower: 308, upper: 916))
    }

    @Test(
        "A slice's first cell follows its anchor",
        arguments: [
            (AxisSlice(fraction: .third, anchor: .leading), 0),
            (AxisSlice(fraction: .third, anchor: .center), 1),
            (AxisSlice(fraction: .third, anchor: .trailing), 2),
            (AxisSlice(fraction: .twoThirds, anchor: .trailing), 1),
            (AxisSlice(fraction: .half, anchor: .trailing), 1),
            (AxisSlice.whole, 0),
        ]
    )
    func firstCell(slice: AxisSlice, expected: Int) {
        #expect(slice.firstCell == expected)
    }

    @Test(
        "A slice covers the cells its anchor and size say",
        arguments: [
            (AxisSlice(fraction: .third, anchor: .center), 1..<2),
            (AxisSlice(fraction: .twoThirds, anchor: .trailing), 1..<3),
            (AxisSlice(fraction: .half, anchor: .leading), 0..<1),
            (AxisSlice.whole, 0..<1),
        ]
    )
    func cells(slice: AxisSlice, expected: Range<Int>) {
        #expect(slice.cells == expected)
    }

    @Test("A gap too big for the segment is dropped, so the thirds touch instead of vanishing")
    func oversizedGap() {
        let tiny = AxisSegment(lower: 0, length: 10)
        let thirds = [SnapAnchor.leading, .center, .trailing].map { anchor in
            tiny.slice(AxisSlice(fraction: .third, anchor: anchor), gap: 8)
        }
        #expect(
            thirds == [
                AxisSegment(lower: 0, upper: 3), AxisSegment(lower: 3, upper: 7), AxisSegment(lower: 7, upper: 10),
            ])
    }

    @Test("A slice of a fractional segment stays inside it, on whole points")
    func fractionalSegment() {
        let segment = AxisSegment(lower: 7.5, upper: 1504.5)
        #expect(segment.slice(.whole, gap: 8) == AxisSegment(lower: 8, upper: 1504))
        #expect(
            segment.slice(AxisSlice(fraction: .half, anchor: .trailing), gap: 8) == AxisSegment(lower: 760, upper: 1504)
        )
    }
}

@Suite("Snap geometry: placing segments")
struct AxisSegmentPlacementTests {
    let bounds = AxisSegment(lower: 0, upper: 100)

    @Test(
        "Fitting moves a segment just far enough to lie inside the bounds",
        arguments: [
            // Already inside: unchanged.
            (AxisSegment(lower: 10, upper: 40), AxisSegment(lower: 10, upper: 40)),
            // Sticks out past the lower end: moves up.
            (AxisSegment(lower: -20, upper: 10), AxisSegment(lower: 0, upper: 30)),
            // Sticks out past the upper end: moves down.
            (AxisSegment(lower: 90, upper: 120), AxisSegment(lower: 70, upper: 100)),
            // Longer than the bounds: shrinks to them.
            (AxisSegment(lower: -50, upper: 150), AxisSegment(lower: 0, upper: 100)),
            // Entirely outside: comes back to the nearest end.
            (AxisSegment(lower: 300, upper: 320), AxisSegment(lower: 80, upper: 100)),
        ]
    )
    func fitted(segment: AxisSegment, expected: AxisSegment) {
        #expect(segment.fitted(in: bounds) == expected)
    }

    @Test("Centering keeps the length and splits the slack evenly")
    func centered() {
        #expect(AxisSegment(lower: 0, upper: 30).centered(in: bounds) == AxisSegment(lower: 35, upper: 65))
    }

    @Test("Centering shrinks a segment longer than the bounds")
    func centeredOversized() {
        #expect(AxisSegment(lower: -10, upper: 500).centered(in: bounds) == bounds)
    }

    @Test("Mapping keeps the relative position and length")
    func mapped() {
        let source = AxisSegment(lower: 0, upper: 1000)
        let destination = AxisSegment(lower: -2000, upper: -1500)
        let segment = AxisSegment(lower: 250, upper: 750)
        #expect(segment.mapped(from: source, to: destination) == AxisSegment(lower: -1875, upper: -1625))
    }
}

@Suite("Snap geometry: rounding")
struct SnapRoundingTests {
    @Test(
        "Each end rounds to the nearest whole point, halves going up",
        arguments: [
            (AxisSegment(lower: 0.5, upper: 2.4), AxisSegment(lower: 1, upper: 2)),
            (AxisSegment(lower: -0.5, upper: 1.5), AxisSegment(lower: 0, upper: 2)),
            (AxisSegment(lower: -2.6, upper: -1.5), AxisSegment(lower: -3, upper: -1)),
            (AxisSegment(lower: 10, upper: 20), AxisSegment(lower: 10, upper: 20)),
        ]
    )
    func roundsEnds(segment: AxisSegment, expected: AxisSegment) {
        #expect(segment.roundedToWholePoints() == expected)
    }

    @Test(
        "Rounding inward keeps only the whole points inside a segment",
        arguments: [
            (AxisSegment(lower: 0.5, upper: 2.4), AxisSegment(lower: 1, upper: 2)),
            (AxisSegment(lower: 7.5, upper: 1504.5), AxisSegment(lower: 8, upper: 1504)),
            (AxisSegment(lower: -4.5, upper: -0.5), AxisSegment(lower: -4, upper: -1)),
            (AxisSegment(lower: 10, upper: 20), AxisSegment(lower: 10, upper: 20)),
            // No whole point inside: empty, at the rounded-up lower end.
            (AxisSegment(lower: 0.2, upper: 0.8), AxisSegment(lower: 1, upper: 1)),
        ]
    )
    func roundsInward(segment: AxisSegment, expected: AxisSegment) {
        #expect(segment.roundedInward() == expected)
    }

    @Test("A whole-point gap survives rounding on both sides of zero")
    func gapAcrossZero() {
        // Standard rounding sends -4.5 to -5 but 3.5 to 4, which would widen
        // this 8-point gap to 9.
        let left = AxisSegment(lower: -100.5, upper: -4.5).roundedToWholePoints()
        let right = AxisSegment(lower: 3.5, upper: 99.5).roundedToWholePoints()
        #expect(right.lower - left.upper == 8)
    }

    @Test("Rounding a rectangle rounds all four edges separately")
    func roundsRectEdges() {
        let rect = CGRect(x: 10.5, y: 20.4, width: 100.2, height: 50.2)
        // Edges: x 10.5...110.7, y 20.4...70.6.
        #expect(SnapGeometry.roundedToWholePoints(rect) == CGRect(x: 11, y: 20, width: 100, height: 51))
    }
}

@Suite("Snap geometry: rectangles")
struct SnapGeometryRectTests {
    let area = CGRect(x: 0, y: 25, width: 1000, height: 600)

    @Test("Fitting a rectangle fits each axis independently")
    func fit() {
        let window = CGRect(x: 900, y: 0, width: 300, height: 200)
        #expect(SnapGeometry.fit(window, in: area) == CGRect(x: 700, y: 25, width: 300, height: 200))
    }

    @Test("Centering keeps the size and centers in the area")
    func center() {
        let window = CGRect(x: 0, y: 0, width: 400, height: 200)
        #expect(SnapGeometry.center(window, in: area) == CGRect(x: 300, y: 225, width: 400, height: 200))
    }

    @Test("Transferring keeps the relative frame on the destination")
    func transfer() {
        let destination = CGRect(x: -2000, y: -500, width: 2000, height: 1200)
        // The top-left quarter of the source area.
        let window = CGRect(x: 0, y: 25, width: 500, height: 300)
        #expect(
            SnapGeometry.transfer(window, from: area, to: destination)
                == CGRect(x: -2000, y: -500, width: 1000, height: 600))
    }

    @Test("Transferring fits a window that stuck out of the source area")
    func transferFits() {
        let destination = CGRect(x: 1000, y: 0, width: 500, height: 300)
        // Hangs 100 points below the source area.
        let window = CGRect(x: 500, y: 425, width: 200, height: 300)
        #expect(
            SnapGeometry.transfer(window, from: area, to: destination)
                == CGRect(x: 1250, y: 150, width: 100, height: 150))
    }
}
