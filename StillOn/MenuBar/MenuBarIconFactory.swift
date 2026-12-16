import AppKit

/// Draws the menu bar glyph: Apple's own `infinity` symbol, sized to sit
/// naturally beside the system menu bar extras, with a small status dot.
///
/// Everything is a template image, so macOS tints it correctly in every menu
/// bar and appearance. The symbol is drawn vectorially and therefore stays crisp
/// at 1x and 2x.
enum MenuBarIconFactory {
    static func image(style: MenuBarIconStyle, isActive: Bool, limited: Bool) -> NSImage {
        let size = NSSize(width: 25, height: 18)
        let showsDot = isActive || limited
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()

            // The glyph is centered in the item when there is no status dot,
            // and nudged left to make room for the dot when it is shown.
            let glyphWidth: CGFloat
            let centerX: CGFloat
            switch style {
            case .brand:
                glyphWidth = 21.0
                centerX = showsDot ? 10.7 : size.width / 2
            case .compact:
                glyphWidth = 17.0
                centerX = showsDot ? 9.6 : size.width / 2
            }

            if !drawLogo(width: glyphWidth, centerX: centerX) {
                drawInfinity(width: glyphWidth, centerX: centerX)
            }

            if showsDot {
                drawStatusDot(active: isActive,
                              x: style == .brand ? 22.2 : 19.9)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Glyph

    /// The brand mark (a solid minimalist infinity), drawn as a template.
    /// Returns false when the asset is unavailable so the SF Symbols fallback
    /// can take over.
    private static func drawLogo(width: CGFloat, centerX: CGFloat) -> Bool {
        guard let logo = NSImage(named: "MenuBarLogo"), logo.size.width > 0 else { return false }
        let height = width * logo.size.height / logo.size.width
        logo.draw(in: NSRect(x: centerX - width / 2,
                             y: 9 - height / 2,
                             width: width,
                             height: height))
        return true
    }

    /// SF Symbols' infinity, scaled to the requested optical width.
    private static func drawInfinity(width targetWidth: CGFloat, centerX: CGFloat) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: "infinity",
                                   accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }

        let symbolSize = symbol.size
        guard symbolSize.width > 0, symbolSize.height > 0 else { return }
        let scale = targetWidth / symbolSize.width
        let width = symbolSize.width * scale
        let height = symbolSize.height * scale
        symbol.draw(in: NSRect(x: centerX - width / 2,
                               y: 9 - height / 2,
                               width: width,
                               height: height))
    }

    private static func drawStatusDot(active: Bool, x: CGFloat) {
        let rect = NSRect(x: x, y: 13.5, width: 2.2, height: 2.2)
        // Template images use alpha, so a half-opacity dot reads as "limited".
        NSColor(white: 0, alpha: active ? 1 : 0.55).setFill()
        NSBezierPath(ovalIn: rect).fill()
    }
}
