import SwiftUI
import AppKit

@main
struct GLMUsageBarApp: App {
    @StateObject private var vm = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(vm: vm)
        } label: {
            Image(nsImage: renderMenuBarImage(text: vm.menuBarTitle, color: vm.menuBarNSColor))
        }
        .menuBarExtraStyle(.window)
    }

    private func renderMenuBarImage(text: String, color: NSColor) -> NSImage {
        let fontSize: CGFloat = 13
        let fontWeight: NSFont.Weight = .medium
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: fontWeight)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let textSize = attributed.size()

        let scale: CGFloat = 2.0 // Retina
        let width = Int(ceil(textSize.width + 4) * scale)
        let height = Int(ceil(textSize.height) * scale)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: textSize)
        }
        rep.size = NSSize(width: ceil(textSize.width + 4), height: ceil(textSize.height))

        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current = ctx
        attributed.draw(at: NSPoint(x: 2, y: 0))
        NSGraphicsContext.restoreGraphicsState()

        let img = NSImage(size: NSSize(width: ceil(textSize.width + 4), height: ceil(textSize.height)))
        img.addRepresentation(rep)
        // Template image: the system auto-tints it to the correct contrast color
        // on every display's menu bar (white on dark bar, black on light bar),
        // exactly like the built-in status icons. The rendered color/alpha is
        // used only for the glyph shape; hue is ignored.
        img.isTemplate = true
        return img
    }
}
