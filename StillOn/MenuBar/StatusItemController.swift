import AppKit
import Observation
import SwiftUI

/// Owns the menu bar item, its arrowless popover panel and the right-click menu.
///
/// The popover is a borderless, non-activating `NSPanel` (not `NSPopover`) so it
/// renders flat — no arrow — like the native macOS menu bar popovers. Dismissal
/// on an outside click is handled with a global event monitor.
@MainActor
final class StatusItemController: NSObject {
    private let app: AppState
    private let statusItem: NSStatusItem
    private var panel: NSPanel?
    private var hosting: NSHostingController<PopoverView>?
    private var eventMonitor: Any?

    private var lastIconKey = ""

    var onOpenSettings: ((SettingsTab) -> Void)?
    var onQuit: (() -> Void)?

    init(app: AppState) {
        self.app = app
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureButton()
    }

    var popoverIsShown: Bool { panel?.isVisible ?? false }

    #if DEBUG
    func capturePopover(to url: URL) {
        guard let view = panel?.contentViewController?.view else { return }
        DebugWindowCapture.capture(view, to: url)
    }
    #endif

    // MARK: - Setup

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel(String(localized: "StillOn"))
        refreshIcon()
    }

    private func makePanel() -> NSPanel {
        let panel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: Theme.popoverWidth, height: 520),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onCancel = { [weak self] in self?.closePopover() }
        return panel
    }

    /// Views are created on first open: with the panel closed there is no
    /// SwiftUI tree in memory.
    private func ensureContent() {
        if panel == nil {
            panel = makePanel()
        }
        guard let panel, hosting == nil else { return }

        let root = PopoverView(
            app: app,
            onOpenSettings: { [weak self] tab in
                self?.closePopover()
                self?.onOpenSettings?(tab)
            },
            onQuit: { [weak self] in
                self?.closePopover()
                self?.onQuit?()
            },
            onOpenLink: { [weak self] url in
                self?.closePopover()
                NSWorkspace.shared.open(url)
            }
        )
        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = [.preferredContentSize]
        // The panel has no material of its own; apply the in-app appearance to
        // the content so a forced Dark Mode renders correctly.
        let appearance = AppAppearance.nsAppearance(for: app.settings.appearance)
        controller.view.appearance = appearance
        hosting = controller
        panel.contentViewController = controller

        controller.view.layoutSubtreeIfNeeded()
        let fitting = controller.view.fittingSize
        if fitting.width > 0, fitting.height > 0 {
            panel.setContentSize(fitting)
        }
    }

    /// Warms layout and the preferred size so the first open is instant.
    func prepare() {
        ensureContent()
    }

    // MARK: - Icon

    func startObserving() {
        refreshIcon()
        observeIconInputs()
    }

    private func observeIconInputs() {
        withObservationTracking {
            _ = app.powerManager.snapshot.state
            _ = app.settings.menuBarStyle
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.refreshIcon()
                self.observeIconInputs()
            }
        }
    }

    func stopObserving() { }

    func refreshIcon() {
        let state = app.powerManager.snapshot.state
        let isActive = state == .active
        let limited = state == .limitedSupport || state == .attentionRequired
        let key = "\(app.settings.menuBarStyle.rawValue)-\(isActive)-\(limited)"
        guard key != lastIconKey else { return }
        lastIconKey = key

        statusItem.button?.image = MenuBarIconFactory.image(style: app.settings.menuBarStyle,
                                                            isActive: isActive,
                                                            limited: limited)
        let description: String
        switch state {
        case .active: description = String(localized: "StillOn — protection verified")
        case .limitedSupport: description = String(localized: "StillOn — limited protection")
        case .attentionRequired: description = String(localized: "StillOn — attention required")
        case .error: description = String(localized: "StillOn — error")
        case .activating: description = String(localized: "StillOn — activating")
        case .inactive: description = String(localized: "StillOn — inactive")
        case .unsupported: description = String(localized: "StillOn — unsupported")
        }
        statusItem.button?.toolTip = description
        statusItem.button?.setAccessibilityLabel(description)
    }

    // MARK: - Interaction

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else { toggle(); return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
        } else {
            toggle()
        }
    }

    private func toggle() {
        if popoverIsShown { closePopover() } else { showPopover() }
    }

    func showPopover() {
        guard !popoverIsShown, let button = statusItem.button else { return }
        ensureContent()
        positionPanel()
        app.uiDidAppear()
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        startEventMonitor()
        NotificationCenter.default.post(name: .stillOnPopoverDidShow, object: nil)
    }

    func closePopover() {
        guard popoverIsShown else { return }
        stopEventMonitor()
        panel?.orderOut(nil)
        app.uiDidDisappear()
        // Drop the SwiftUI tree: countdowns and agent rows schedule 1 s updates,
        // and the panel keeps its content controller alive after closing.
        // Rebuilding on demand keeps the app completely idle (and its memory
        // lower) while closed.
        panel?.contentViewController = nil
        hosting = nil
        NotificationCenter.default.post(name: .stillOnPopoverDidClose, object: nil)
    }

    /// Centers the panel under the menu bar item, keeping it on screen.
    private func positionPanel() {
        guard let panel, let button = statusItem.button, let buttonWindow = button.window else { return }
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = panel.frame.size
        var x = buttonRect.midX - size.width / 2
        if let screen = buttonWindow.screen {
            let visible = screen.visibleFrame
            x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        }
        let y = buttonRect.minY - size.height - 6
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// Closes the panel when the user clicks anywhere outside it (the same
    /// transient behaviour `NSPopover` provided). Local clicks — on the status
    /// item itself or inside the panel — are handled elsewhere.
    private func startEventMonitor() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, let panel = self.panel, panel.isVisible else { return }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                DispatchQueue.main.async { self.closePopover() }
            }
        }
    }

    private func stopEventMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()

        let status = NSMenuItem(title: app.powerManager.snapshot.state.title, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let toggleTitle = app.powerManager.snapshot.isProtecting ? String(localized: "Turn Protection Off") : String(localized: "Keep Mac Awake")
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(menuToggleProtection), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let settingsItem = NSMenuItem(title: String(localized: "Settings…"), action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: String(localized: "Quit StillOn"), action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuToggleProtection() {
        Task { await app.setProtection(!app.powerManager.snapshot.isProtecting) }
    }

    @objc private func menuOpenSettings() {
        onOpenSettings?(.general)
    }

    @objc private func menuQuit() {
        onQuit?()
    }
}

/// A borderless panel refuses key status by default, which would leave the
/// custom timer field unable to receive typing. This one accepts it, without
/// becoming the main window, and closes on Escape.
final class PopoverPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

extension Notification.Name {
    static let stillOnPopoverDidShow = Notification.Name("com.stillon.popoverDidShow")
    static let stillOnPopoverDidClose = Notification.Name("com.stillon.popoverDidClose")
}
