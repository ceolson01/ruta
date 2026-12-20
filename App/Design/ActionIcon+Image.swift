import AppKit
import SwiftUI

extension ActionIcon {
    /// The icon as a template image, with pixels drawn for 1x and 2x screens.
    ///
    /// Drawn the first time it's asked for and kept: the menu rebuilds its
    /// items whenever something it shows changes (a mark, a hotkey), and
    /// handing back the same image each time means nothing is redrawn.
    ///
    /// A template image is one AppKit tints itself: dark in a light menu,
    /// light in a dark one, white on a highlighted item, dimmed when the item
    /// is disabled. Only the image's opacity matters, which is why every
    /// diagram is drawn in black.
    var image: NSImage {
        if let image = ActionIconCache.images[self] {
            return image
        }
        let image = makeImage()
        ActionIconCache.images[self] = image
        return image
    }

    /// The pixels for each scale a Mac display uses, in one image.
    ///
    /// Bitmaps drawn at each scale, rather than one drawing scaled to fit,
    /// so that edges land on whole pixels at 1x as well as at 2x (see
    /// ``DiagramCanvas``). AppKit picks the one that matches the screen.
    private func makeImage() -> NSImage {
        let image = NSImage(size: DiagramMetrics.size)
        for scale in [1, 2] {
            if let bitmap = bitmap(scale: scale) {
                image.addRepresentation(bitmap)
            }
        }
        image.isTemplate = true
        return image
    }

    /// The icon drawn at `scale` pixels per point, or nil if the system
    /// can't make the bitmap.
    func bitmap(scale: Int) -> NSBitmapImageRep? {
        let size = DiagramMetrics.size
        let width = Int(size.width) * scale
        let height = Int(size.height) * scale
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        // Flip, so y grows downward like everything else Ruta draws from.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(on: DiagramCanvas(context: context, scale: CGFloat(scale)))
        guard let cgImage = context.makeImage() else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        bitmap.size = size
        return bitmap
    }
}

/// Every icon drawn so far.
///
/// A cache of drawings that never change, not a service: nothing depends on
/// it and nothing could be swapped in for it, so there's nothing to inject.
/// Main-actor, like the menu and the Settings views that read it.
private enum ActionIconCache {
    static var images: [ActionIcon: NSImage] = [:]
}

extension Image {
    /// The image of `icon`, tinted like an SF Symbol in the same place.
    init(_ icon: ActionIcon) {
        self.init(nsImage: icon.image)
    }
}
