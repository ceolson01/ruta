// Renders Ruta's app icon: a 1024 master and every macOS size.
//
// Run from the repository root:  swift Scripts/art/generate-app-icon.swift
//
// Palette: birch #E8E2D6, snow #F7F5F0, fjord blue #5B7C99, charcoal #2E2E2E.
// Follows Apple's macOS icon grid: an 824 x 824 body centred in the 1024
// canvas, with a continuous corner radius of about 185 pt.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outputDirectory = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: colorSpace,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
        ])!
}

let birch: UInt32 = 0xE8E2D6
let snow: UInt32 = 0xF7F5F0
let fjord: UInt32 = 0x5B7C99
let charcoal: UInt32 = 0x2E2E2E

/// Draws the icon into a context whose coordinate space is 1024 x 1024 with the origin at the bottom-left.
func drawIcon(in context: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // The body casts a soft shadow, as every macOS icon does.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: color(charcoal, alpha: 0.3))
    context.setFillColor(color(snow))
    context.addPath(bodyPath)
    context.fillPath()
    context.restoreGState()

    // Snow at the top fading to birch at the bottom.
    context.saveGState()
    context.addPath(bodyPath)
    context.clip()
    let gradient = CGGradient(colorsSpace: colorSpace, colors: [color(snow), color(birch)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(
        gradient, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
    context.restoreGState()

    // A 2 x 3 grid (two columns, three rows) inside the body. The top-left tile spans two rows.
    let gap: CGFloat = 36
    let grid = body.insetBy(dx: 110, dy: 80)
    let tileWidth = (grid.width - gap) / 2
    let tileHeight = (grid.height - 2 * gap) / 3
    func tile(column: Int, row: Int, rows: Int = 1) -> CGRect {
        // Row 0 is the top row.
        let top = grid.maxY - CGFloat(row) * (tileHeight + gap)
        let height = CGFloat(rows) * tileHeight + CGFloat(rows - 1) * gap
        return CGRect(x: grid.minX + CGFloat(column) * (tileWidth + gap), y: top - height, width: tileWidth, height: height)
    }
    let tiles: [(CGRect, UInt32)] = [
        (tile(column: 0, row: 0, rows: 2), fjord),
        (tile(column: 1, row: 0), birch),
        (tile(column: 1, row: 1), birch),
        (tile(column: 0, row: 2), birch),
        (tile(column: 1, row: 2), birch),
    ]
    for (rect, fill) in tiles {
        let path = CGPath(roundedRect: rect, cornerWidth: 34, cornerHeight: 34, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(charcoal, alpha: 0.28))
        context.setFillColor(color(fill))
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
        // A hairline at the edge keeps birch tiles readable against the birch gradient.
        context.setStrokeColor(color(charcoal, alpha: 0.08))
        context.setLineWidth(2)
        context.addPath(path)
        context.strokePath()
    }
}

/// Renders the icon at `pixels` x `pixels` and writes it as a PNG.
func writePNG(pixels: Int, to url: URL) throws {
    guard
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fatalError("Couldn't create a \(pixels)px context") }
    context.interpolationQuality = .high
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon(in: context)
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("Couldn't create \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(url.path)") }
}

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

struct Slot {
    let points: Int
    let scale: Int
    var pixels: Int { points * scale }
    var filename: String { "icon_\(points)x\(points)@\(scale)x.png" }
}
let slots = [16, 32, 128, 256, 512].flatMap { [Slot(points: $0, scale: 1), Slot(points: $0, scale: 2)] }

try writePNG(pixels: 1024, to: URL(fileURLWithPath: "Scripts/art/AppIcon-1024.png"))
for slot in slots {
    try writePNG(pixels: slot.pixels, to: outputDirectory.appendingPathComponent(slot.filename))
}

let entries = slots.map { slot in
    "    { \"filename\" : \"\(slot.filename)\", \"idiom\" : \"mac\", \"scale\" : \"\(slot.scale)x\", \"size\" : \"\(slot.points)x\(slot.points)\" }"
}
let contents = """
    {
      "images" : [
    \(entries.joined(separator: ",\n"))
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """
try contents.write(to: outputDirectory.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Wrote \(slots.count) icons and the 1024 master")
