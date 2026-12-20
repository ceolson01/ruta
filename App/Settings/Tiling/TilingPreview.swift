import RutaCore
import SwiftUI

/// Thumbnails of the grid for 1 to 9 windows under the current settings,
/// updating as the controls change.
struct TilingPreview: View {
    /// The options to preview.
    let options: GridOptions
    /// The gaps to preview.
    let gaps: GapOptions

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.sm), count: 3)

    var body: some View {
        let sample = TilingSample(options: options, gaps: gaps)
        LazyVGrid(columns: columns, spacing: Theme.Spacing.sm) {
            ForEach(sample.layouts) { layout in
                VStack(spacing: Theme.Spacing.xxs) {
                    DisplayThumbnail(
                        frames: layout.frames, focusedIndex: layout.focusedIndex,
                        displaySize: TilingSample.displaySize)
                    Text(layout.windowCount == 1 ? "1 window" : "\(layout.windowCount) windows")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

#Preview("Tiling preview") {
    TilingPreview(options: GridOptions(), gaps: GapOptions())
        .padding()
        .frame(width: Theme.settingsWidth)
}

#Preview("Tiling preview, 20 pt gaps") {
    TilingPreview(options: GridOptions(), gaps: GapOptions(inner: 20, screenEdge: EdgeInsets(all: 20)))
        .padding()
        .frame(width: Theme.settingsWidth)
}
