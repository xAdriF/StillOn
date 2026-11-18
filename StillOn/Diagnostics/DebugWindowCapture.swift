#if DEBUG
import AppKit

/// Developer-only window capture used to verify real AppKit rendering (native
/// controls, materials, shadows) without Screen Recording permission.
enum DebugWindowCapture {
    @MainActor
    static func capture(_ view: NSView, to url: URL) {
        view.layoutSubtreeIfNeeded()
        guard let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            NSLog("StillOnCapture: no bitmap representation")
            return
        }
        view.cacheDisplay(in: view.bounds, to: representation)

        // `cacheDisplay` renders only the view content. The window material
        // behind it is missing, which leaves dark-mode captures transparent.
        // Composite over the appearance's window background so the PNG matches
        // what the user actually sees.
        let size = view.bounds.size
        guard let flattened = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: representation.pixelsWide,
            pixelsHigh: representation.pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        flattened.size = size

        guard let representationImage = representation.cgImage,
              let context = NSGraphicsContext(bitmapImageRep: flattened) else { return }
        let cg = context.cgContext
        let bounds = CGRect(origin: .zero, size: size)
        var backgroundColor = NSColor.windowBackgroundColor
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            backgroundColor = NSColor.windowBackgroundColor
        }
        cg.setFillColor(backgroundColor.cgColor)
        cg.fill(bounds)
        cg.draw(representationImage, in: bounds)

        guard let data = flattened.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
        NSLog("StillOnCapture: wrote \(url.lastPathComponent) \(flattened.pixelsWide)x\(flattened.pixelsHigh)")
    }
}
#endif
