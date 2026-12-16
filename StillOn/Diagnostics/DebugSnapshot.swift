#if DEBUG
import AppKit
import SwiftUI

/// Developer-only: renders the real SwiftUI views to PNG files so the design can
/// be reviewed without clicking through the app. Enabled with
/// `STILLON_SNAPSHOT_DIR=/some/dir`, never available in release builds.
enum DebugSnapshot {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["STILLON_SNAPSHOT_DIR"] != nil
    }

    @MainActor
    static func export(app: AppState) {
        guard let path = ProcessInfo.processInfo.environment["STILLON_SNAPSHOT_DIR"] else { return }
        NSLog("StillOn: snapshot export start")
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let popover = PopoverView(app: app, onOpenSettings: { _ in }, onQuit: {})
            .fixedSize(horizontal: false, vertical: true)
            .background(Color(nsColor: .windowBackgroundColor))

        render(popover, to: directory.appendingPathComponent("popover-light.png"), scheme: .light)
        render(popover, to: directory.appendingPathComponent("popover-dark.png"), scheme: .dark)

        func settings<V: View>(_ view: V, name: String, scheme: ColorScheme) {
            render(view.frame(width: 580).fixedSize(horizontal: false, vertical: true)
                    .background(Color(nsColor: .windowBackgroundColor)),
                   to: directory.appendingPathComponent(name), scheme: scheme)
        }

        for style in MenuBarIconStyle.allCases {
            renderMenuBarGlyph(style: style, directory: directory)
        }

        settings(GeneralSettingsView(app: app), name: "settings-general.png", scheme: .light)
        settings(PowerSettingsView(app: app), name: "settings-power.png", scheme: .dark)
        settings(AgentsSettingsView(app: app), name: "settings-agents.png", scheme: .light)
        settings(AppearanceSettingsView(app: app), name: "settings-appearance.png", scheme: .light)
        settings(AboutSettingsView(app: app), name: "settings-about.png", scheme: .light)
        render(OnboardingView(app: app, onFinished: {})
                .background(Color(nsColor: .windowBackgroundColor)),
               to: directory.appendingPathComponent("onboarding-1.png"), scheme: .light)
    }

    @MainActor
    private static func renderMenuBarGlyph(style: MenuBarIconStyle, directory: URL) {
        let scale: CGFloat = 8
        let size = NSSize(width: 25 * scale, height: 18 * scale)
        let glyph = MenuBarIconFactory.image(style: style, isActive: true, limited: false)
        let bounds = NSRect(origin: .zero, size: size)

        func write(background: NSColor, glyphColor: NSColor?, name: String) {
            let canvas = NSImage(size: size)
            canvas.lockFocus()
            background.setFill()
            bounds.fill()
            if let glyphColor {
                let layer = NSImage(size: size)
                layer.lockFocus()
                glyphColor.setFill()
                bounds.fill()
                glyph.draw(in: bounds, from: .zero, operation: .destinationIn, fraction: 1)
                layer.unlockFocus()
                layer.draw(in: bounds)
            } else {
                glyph.draw(in: bounds)
            }
            canvas.unlockFocus()
            guard let tiff = canvas.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else { return }
            try? png.write(to: directory.appendingPathComponent(name))
        }

        write(background: NSColor(white: 0.93, alpha: 1), glyphColor: nil,
              name: "menubar-\(style.rawValue).png")
        write(background: NSColor(white: 0.12, alpha: 1), glyphColor: .white,
              name: "menubar-\(style.rawValue)-dark.png")
    }

    @MainActor
    private static func render<V: View>(_ view: V, to url: URL, scheme: ColorScheme) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme)
            .environment(\.isSnapshotMode, true))
        renderer.scale = 2
        renderer.isOpaque = true
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            NSLog("StillOnSnapshot: failed to render \(url.lastPathComponent)")
            return
        }
        try? png.write(to: url)
    }
}
#endif
