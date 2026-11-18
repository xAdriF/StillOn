import AppKit
import SwiftUI

/// Native settings window hosting the SwiftUI tab view.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let app: AppState
    private var window: NSWindow?
    private var uiRegistered = false

    init(app: AppState) {
        self.app = app
    }

    func show(tab: SettingsTab = .general) {
        app.settingsTab = tab
        if window == nil { makeWindow() }
        guard let window else { return }
        if !uiRegistered {
            uiRegistered = true
            app.uiDidAppear()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let hosting = NSHostingController(rootView: SettingsView(app: app))
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "StillOn Settings")
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 700, height: 600))
        window.titlebarAppearsTransparent = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
    }

    func windowWillClose(_ notification: Notification) {
        if uiRegistered {
            uiRegistered = false
            app.uiDidDisappear()
        }
    }

    #if DEBUG
    func capture(to url: URL) {
        guard let view = window?.contentView else { return }
        DebugWindowCapture.capture(view, to: url)
    }
    #endif
}

/// First-run window. 560×600, no sidebar, three focused steps.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let app: AppState
    private var window: NSWindow?
    private var onFinish: (() -> Void)?
    private var uiRegistered = false

    init(app: AppState) {
        self.app = app
    }

    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        if !uiRegistered {
            uiRegistered = true
            app.uiDidAppear()
        }
        let root = OnboardingView(app: app) { [weak self] in
            self?.dismiss(completed: true)
        }
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "Welcome to StillOn")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func dismiss(completed: Bool) {
        if !completed, !app.settings.hasCompletedOnboarding {
            // Closing the window early still counts as a decision; automation
            // stays on and closed-lid support can be set up later in Settings.
            app.settings.hasCompletedOnboarding = true
            app.settings.lastSeenVersion = AppInfo.version
        }
        window?.close()
        window = nil
        app.isShowingOnboarding = false
        onFinish?()
        onFinish = nil
    }

    #if DEBUG
    func capture(to url: URL) {
        guard let view = window?.contentView else { return }
        DebugWindowCapture.capture(view, to: url)
    }
    #endif

    func windowWillClose(_ notification: Notification) {
        if uiRegistered {
            uiRegistered = false
            app.uiDidDisappear()
        }
        if app.isShowingOnboarding {
            if !app.settings.hasCompletedOnboarding {
                app.settings.hasCompletedOnboarding = true
                app.settings.lastSeenVersion = AppInfo.version
            }
            app.isShowingOnboarding = false
            onFinish?()
            onFinish = nil
        }
    }
}
