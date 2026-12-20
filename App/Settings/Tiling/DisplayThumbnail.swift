import RutaCore
import SwiftUI

/// A small drawing of a display with its windows, the focused one tinted
/// with the accent color.
struct DisplayThumbnail: View {
    /// Window frames in the display's own coordinates.
    let frames: [CGRect]
    /// The frame to tint, if any.
    let focusedIndex: Int?
    /// The display's size, which sets the scale and the 16:10 shape.
    let displaySize: CGSize

    /// How far each window is drawn inside its frame, on every side, in the
    /// thumbnail's own points. Windows touch by default (no gaps), and at this
    /// scale even an 8-point gap is under a point wide, so without it the
    /// windows would merge into one block. Half a point a side leaves a
    /// hairline between neighbors; a configured gap still widens it.
    private static let windowInset: CGFloat = 0.5

    var body: some View {
        Canvas { context, size in
            let scale = size.width / displaySize.width
            for (index, frame) in frames.enumerated() {
                let rect = CGRect(
                    x: frame.minX * scale, y: frame.minY * scale,
                    width: frame.width * scale, height: frame.height * scale
                )
                .insetBy(dx: Self.windowInset, dy: Self.windowInset)
                let isFocused = index == focusedIndex
                let shape = Path(roundedRect: rect, cornerRadius: 1.5)
                context.fill(shape, with: .color(isFocused ? Theme.accent : Theme.text.opacity(0.28)))
            }
        }
        .aspectRatio(displaySize.width / displaySize.height, contentMode: .fit)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.Radius.small))
        .accessibilityHidden(true)
    }
}

#Preview("Display thumbnail") {
    let sample = TilingSample(options: GridOptions(), gaps: GapOptions())
    let layout = sample.layouts[4]
    DisplayThumbnail(
        frames: layout.frames, focusedIndex: layout.focusedIndex, displaySize: TilingSample.displaySize
    )
    .frame(width: 120)
    .padding()
}
