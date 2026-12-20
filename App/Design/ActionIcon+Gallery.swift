import RutaCore
import SwiftUI

// A preview of every icon side by side, at menu size and blown up pixel by
// pixel at 1x and 2x, to check the family reads as one and that every edge
// lands on whole pixels (see `DiagramCanvas`). Nothing here runs in the app.

extension ActionIcon {
    /// The icon's pixels at `scale`, blown up `zoom` times with each pixel
    /// kept a sharp square, tinted like the template it is, so a blurred
    /// edge is easy to spot.
    @ViewBuilder
    fileprivate func pixels(scale: Int, zoom: CGFloat) -> some View {
        if let cgImage = bitmap(scale: scale)?.cgImage {
            Image(decorative: cgImage, scale: CGFloat(scale))
                .renderingMode(.template)
                .interpolation(.none)
                .resizable()
                .frame(width: DiagramMetrics.size.width * zoom, height: DiagramMetrics.size.height * zoom)
        }
    }
}

#Preview("Every icon") {
    // Built from what the menu and Settings list, rather than from a list
    // of its own, so a new action shows up here with nothing to update.
    // Every group's items share one diagram, so any group stands for them.
    let actions = ActionSection.allCases.flatMap(\.actions) + [.command(.tile(.group(UUID())))]
    ScrollView {
        Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.md, verticalSpacing: Theme.Spacing.xs) {
            GridRow {
                Text("Menu size")
                Text("1x pixels")
                Text("2x pixels")
                Text("Action")
            }
            .font(Theme.Typography.caption)
            .foregroundStyle(.secondary)
            ForEach(actions, id: \.self) { action in
                GridRow {
                    Image(action.icon)
                    action.icon.pixels(scale: 1, zoom: 4)
                    action.icon.pixels(scale: 2, zoom: 4)
                    Text(action.title)
                }
            }
        }
        .padding(Theme.Spacing.md)
    }
    .foregroundStyle(Theme.text)
    .background(Theme.background)
    .frame(height: 640)
}
