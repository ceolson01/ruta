import AppKit
import RutaCore

/// The small picture beside each of Ruta's actions, in the menu bar menu and
/// in Settings > Shortcuts.
///
/// Almost every one is a diagram of a screen: a rounded outline with the
/// windows that move drawn solid inside it. A snap diagram fills exactly the
/// region its action puts the window in, measured from the planner (see
/// ``SnapEffect``), so finding "last two thirds" is a glance rather than a
/// read. The actions without a fixed region keep the same parts: a window
/// marked + or − for larger and smaller, two screens and an arrow for the
/// display moves, a back arrow for restore (twice for undo, which takes
/// back every window), a grid of windows for tiling. Marking and clearing
/// marks are SF Symbols drawn on the same canvas, because a pin says "mark"
/// better than any diagram would; tiling the marked windows shows the pin
/// beside its grid to match.
///
/// The sizes they share are ``DiagramMetrics``, the drawing is done on a
/// ``DiagramCanvas``, and each icon is drawn once, as a template image (see
/// ``image``).
enum ActionIcon: Hashable, CaseIterable {
    /// A snap action: where the window goes.
    case snap(SnapAction)
    /// Restore: the focused window goes back where it was.
    case restore
    /// Undo the last layout: every window it moved goes back.
    case undoLayout
    /// Tile the frontmost app's windows.
    case tileFrontmostApp
    /// Tile every visible window.
    case tileAllVisible
    /// Pick apps, then tile their windows.
    case pickApps
    /// Tile a saved group of apps.
    case tileGroup
    /// Tile the marked windows.
    case tileMarked
    /// Mark or unmark the focused window.
    case markWindow
    /// Unmark every window.
    case clearMarks

    /// Every icon: one per snap action, then the rest.
    static var allCases: [ActionIcon] {
        SnapAction.allCases.map(ActionIcon.snap) + [
            .restore, .undoLayout, .tileFrontmostApp, .tileAllVisible, .pickApps, .tileGroup, .tileMarked,
            .markWindow, .clearMarks,
        ]
    }
}

// MARK: - Drawing

extension ActionIcon {
    /// Draws the icon on `canvas`, in points (see ``DiagramCanvas``).
    func draw(on canvas: DiagramCanvas) {
        switch self {
        case .snap(let action):
            Self.drawEffect(action.effect, on: canvas)
        case .restore:
            // One window goes back.
            canvas.screen()
            canvas.symbol(Self.backArrow, pointSize: 9, weight: .semibold, centeredIn: DiagramMetrics.windowArea)
        case .undoLayout:
            // Every window the layout moved goes back.
            canvas.screen()
            let area = DiagramMetrics.windowArea
            let halves = area.divided(atDistance: area.width / 2, from: .minXEdge)
            for half in [halves.slice, halves.remainder] {
                canvas.symbol(Self.backArrow, pointSize: 7, weight: .semibold, centeredIn: half)
            }
        case .tileFrontmostApp:
            canvas.screen()
            canvas.tiles(columns: 2, rows: 2)
        case .tileAllVisible:
            canvas.screen()
            canvas.tiles(columns: 3, rows: 2)
        case .pickApps:
            // Some windows taken, some left: the ones whose apps were picked.
            canvas.screen()
            canvas.tiles(columns: 3, rows: 2) { column, row in (column + row).isMultiple(of: 2) ? .solid : .hollow }
        case .tileGroup:
            canvas.screen()
            canvas.tiles(columns: 2, rows: 1) { column, _ in column == 0 ? .solid : .split }
        case .tileMarked:
            // The marked windows, tiled, and the pin that marked them, as
            // in the items beside it.
            canvas.screen()
            let area = DiagramMetrics.windowArea
            let (windows, pin) = area.divided(atDistance: 10, from: .minXEdge)
            canvas.tiles(columns: 2, rows: 1, in: windows)
            canvas.symbol("pin.fill", pointSize: 8, weight: .regular, centeredIn: pin)
        case .markWindow:
            canvas.symbol("pin", pointSize: 12, weight: .regular, centeredIn: DiagramMetrics.screen)
        case .clearMarks:
            canvas.symbol("pin.slash", pointSize: 12, weight: .regular, centeredIn: DiagramMetrics.screen)
        }
    }

    /// The SF Symbol for going back, in restore and undo.
    private static let backArrow = "arrow.uturn.backward"

    /// Draws what a snap action does.
    private static func drawEffect(_ effect: SnapEffect, on canvas: DiagramCanvas) {
        switch effect {
        case .fills(let region):
            canvas.screen()
            canvas.fill(canvas.window(region))
        case .centers:
            // A window of no particular size, in the middle.
            canvas.screen()
            canvas.fill(canvas.window(CGRect(x: 0.25, y: 0.2, width: 0.5, height: 0.6)))
        case .grows:
            // A big window marked +, like the default hotkey's = key.
            canvas.screen()
            canvas.windowWithSign(size: CGSize(width: 9, height: 7), plus: true)
        case .shrinks:
            canvas.screen()
            canvas.windowWithSign(size: CGSize(width: 7, height: 5), plus: false)
        case .movesToNextDisplay:
            canvas.displayMove(towardRight: true)
        case .movesToPreviousDisplay:
            canvas.displayMove(towardRight: false)
        }
    }
}

// MARK: - Diagram parts

/// How a window in a grid is drawn.
private enum TileStyle {
    /// Filled: a window that moves.
    case solid
    /// Outlined: a window left out.
    case hollow
    /// Two filled windows, one above the other, in the place of one.
    case split
}

extension DiagramCanvas {
    /// Draws the screen's outline around the whole image.
    fileprivate func screen() {
        outline(DiagramMetrics.screen, cornerRadius: DiagramMetrics.screenCornerRadius)
    }

    /// `unit` (fractions of the window area, y down) in points.
    fileprivate func window(_ unit: CGRect) -> CGRect {
        let area = DiagramMetrics.windowArea
        return CGRect(
            x: area.minX + unit.minX * area.width, y: area.minY + unit.minY * area.height,
            width: unit.width * area.width, height: unit.height * area.height)
    }

    /// Draws a grid of `columns` × `rows` windows across `area`, which is
    /// the whole window area unless given, `tileGap` apart, each in the
    /// style `style` gives its place.
    fileprivate func tiles(
        columns: Int, rows: Int, in area: CGRect = DiagramMetrics.windowArea,
        style: (_ column: Int, _ row: Int) -> TileStyle = { _, _ in .solid }
    ) {
        let gap = DiagramMetrics.tileGap
        let width = (area.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let height = (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let tile = CGRect(
                    x: area.minX + CGFloat(column) * (width + gap), y: area.minY + CGFloat(row) * (height + gap),
                    width: width, height: height)
                switch style(column, row) {
                case .solid:
                    fill(tile)
                case .hollow:
                    outline(tile)
                case .split:
                    let half = (tile.height - gap) / 2
                    fill(CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: half))
                    fill(CGRect(x: tile.minX, y: tile.maxY - half, width: tile.width, height: half))
                }
            }
        }
    }

    /// Fills a window of `size`, centered, with a + or − cut out of it.
    ///
    /// Give `size` odd sides. The window's edges then fall on half points,
    /// which round the same way at 1x, so it spans an odd number of pixels
    /// and a 1-point bar through its middle is one centered, crisp row.
    fileprivate func windowWithSign(size: CGSize, plus: Bool) {
        let center = CGPoint(x: DiagramMetrics.windowArea.midX, y: DiagramMetrics.windowArea.midY)
        let windowRect = CGRect(
            x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        fill(windowRect)
        let arm = min(size.width, size.height) / 2 - 1
        let bar = DiagramMetrics.lineWidth / 2
        clear(CGRect(x: center.x - arm, y: center.y - bar, width: arm * 2, height: bar * 2))
        if plus {
            clear(CGRect(x: center.x - bar, y: center.y - arm, width: bar * 2, height: arm * 2))
        }
    }

    /// Two small screens side by side, the window in one of them, and an
    /// arrow under them pointing to the screen the window moves to.
    fileprivate func displayMove(towardRight: Bool) {
        let size = DiagramMetrics.size
        // As wide as fits with a 2-point gap; short enough to leave room
        // for the arrow below.
        let screenSize = CGSize(width: 9, height: 8)
        let left = CGRect(origin: .zero, size: screenSize)
        let right = CGRect(origin: CGPoint(x: size.width - screenSize.width, y: 0), size: screenSize)
        outline(left, cornerRadius: 2)
        outline(right, cornerRadius: 2)
        let destination = towardRight ? right : left
        let inset = DiagramMetrics.lineWidth + DiagramMetrics.inset
        fill(destination.insetBy(dx: inset, dy: inset))

        // The arrow runs under both screens' middles. Its 1-point shaft is
        // centered on the middle of a pixel row (y 11.5, in the space below
        // the screens), so it's one crisp row at 1x, with the head's tip
        // level with it.
        let midY: CGFloat = 11.5
        let halfLength: CGFloat = 6
        let headLength: CGFloat = 2.5
        let direction: CGFloat = towardRight ? 1 : -1
        let start = size.width / 2 - direction * halfLength
        let tip = size.width / 2 + direction * halfLength
        let headBase = tip - direction * headLength
        fill(CGRect(x: min(start, headBase), y: midY - 0.5, width: abs(headBase - start), height: 1), cornerRadius: 0)
        fill(polygon: [
            CGPoint(x: headBase, y: midY - headLength), CGPoint(x: tip, y: midY),
            CGPoint(x: headBase, y: midY + headLength),
        ])
    }
}
