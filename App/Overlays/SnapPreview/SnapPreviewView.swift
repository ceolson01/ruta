import Observation
import RutaCore
import SwiftUI

/// What the preview panel shows, set by ``SnapPreviewController`` and drawn
/// by ``SnapPreviewView``.
///
/// The tile keeps its last place while it fades out, so it fades where it
/// was rather than jumping first.
@Observable
final class SnapPreviewModel {
    /// Where the window will go.
    struct Tile: Equatable {
        /// The frame the window will get, in the panel's own coordinates:
        /// origin at the top-left of the display, y growing downward.
        var rect: CGRect
        /// The zone the pointer is in.
        var zone: SnapZone
    }

    /// The tile, shown or not.
    var tile = Tile(rect: .zero, zone: .topEdge)
    /// Whether the tile shows. Animated: the tile fades and settles in, and
    /// fades out.
    var isVisible = false
}

/// The preview of where a dragged window will go: a soft, translucent tile
/// in the accent colour, exactly the size and place the window will take.
///
/// ## Motion
/// The tile fades in while settling from slightly smaller, fades out, and
/// glides from one zone's frame to the next. With Reduce Motion it only
/// fades: it appears at full size, and changing zones crossfades the old
/// tile into the new one instead of moving it.
struct SnapPreviewView: View {
    let model: SnapPreviewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            SnapPreviewTile()
                .frame(width: model.tile.rect.width, height: model.tile.rect.height)
                .scaleEffect(model.isVisible || reduceMotion ? 1 : Self.appearingScale)
                .offset(x: model.tile.rect.minX, y: model.tile.rect.minY)
                // With Reduce Motion, each zone gets its own tile, so a new
                // zone replaces the old tile (a crossfade) rather than
                // moving it.
                .id(reduceMotion ? AnyHashable(model.tile.zone) : AnyHashable(Self.movingTileID))
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(model.isVisible ? 1 : 0)
        .accessibilityHidden(true)
    }

    /// How large the tile starts as it appears: just short of full size, so
    /// it settles into place rather than popping in.
    private static let appearingScale: CGFloat = 0.96
    /// The one identity the tile keeps while it moves between zones.
    private static let movingTileID = "tile"
}

/// The tile's look: an accent tint, a crisp accent edge, a faint inner
/// highlight and a soft shadow, so it reads on light and dark windows alike.
struct SnapPreviewTile: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.standard, style: .continuous)
        shape
            .fill(Theme.accent.opacity(0.2))
            .overlay(shape.strokeBorder(Theme.accent.opacity(0.8), lineWidth: 2))
            .overlay(
                shape.inset(by: 2)
                    .strokeBorder(Theme.background.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: Color(nsColor: .shadowColor).opacity(0.25), radius: Theme.Spacing.sm, y: Theme.Spacing.xxs)
    }
}

#Preview("Snap preview, left half") {
    let model = SnapPreviewModel()
    model.tile = .init(rect: CGRect(x: 8, y: 33, width: 476, height: 487), zone: .leftEdge)
    model.isVisible = true
    return SnapPreviewView(model: model)
        .frame(width: 960, height: 540)
        .background(Theme.surface)
}
