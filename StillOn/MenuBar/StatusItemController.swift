import AppKit
import Observation
import SwiftUI

/// Owns the menu bar item, its popover and the right-click menu.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let app: AppState
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private var hosting: NSHostingController<PopoverView>?

    private var lastIconKey = ""
    private var showRequestedAt: Date?
    private var closeRequestedAt: Date?

    var onOpenSettings: ((SettingsTab) -> Void)?
    var onQuit: (() -> Void)?

    init(app: AppState) {
        self.app = app
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureButton()
        configurePopover()
    }

    var popoverIsShown: Bool { popover.isShown }

    #if DEBUG
    func capturePopover(to url: URL) {
        guard let view = popover.contentViewController?.view else { return }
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

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = NSSize(width: Theme.popoverWidth, height: 540)
    }

    private func installPopoverContent() {
        let root = PopoverView(
            app: app,
            onOpenSettings: { [weak self] tab in
                self?.closePopover()
                self?.onOpenSettings?(tab)
            },
            onQuit: { [weak self] in
                self?.closePopover()
                self?.onQuit?()
            }
        )
        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = [.preferredContentSize]
        // NSPopover hosts its content in its own window, which does not inherit
        // NSApp.appearance. Apply the in-app override to the popover window (its
        // material) as well as to the content, or a forced Dark Mode leaves
        // white text over a light popover material.
        let appearance = AppAppearance.nsAppearance(for: app.settings.appearance)
        popover.appearance = appearance
        controller.view.appearance = appearance
        hosting = controller
        popover.contentViewController = controller
    }

    /// Warms layout and the preferred size so the first open is instant.
    func prepare() {
        guard let view = hosting?.view else { return }
        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize
        if fitting.width > 0, fitting.height > 0 {
            popover.contentSize = fitting
        }
    }

    /// Views are created on first open: with the popover closed there is no
    /// SwiftUI tree in memory.
    private func ensureContent() {
        guard popover.contentViewController == nil else { return }
        installPopoverContent()
        prepare()
    }

    /// Re-renders the icon only when the protection state or the chosen style
    /// changes. No polling.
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

    // MARK: - Icon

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
        if popover.isShown { closePopover() } else { showPopover() }
    }

    func showPopover() {
        guard !popover.isShown, let button = statusItem.button else { return }
        showRequestedAt = Date()
        ensureContent()
        app.uiDidAppear()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        NotificationCenter.default.post(name: .stillOnPopoverDidShow, object: nil)
    }

    func closePopover() {
        closeRequestedAt = Date()
        popover.performClose(nil)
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

    // MARK: - NSPopoverDelegate

    nonisolated func popoverDidShow(_ notification: Notification) {
        #if DEBUG
        Task { @MainActor in
            if let start = self.showRequestedAt {
                NSLog("StillOn: popover shown in %.0f ms", Date().timeIntervalSince(start) * 1000)
            }
        }
        #endif
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        Task { @MainActor in
            #if DEBUG
            if let start = self.closeRequestedAt {
                NSLog("StillOn: popover closed in %.0f ms", Date().timeIntervalSince(start) * 1000)
            }
            #endif
            self.app.uiDidDisappear()
            // Drop the SwiftUI tree: countdowns and agent rows schedule 1 s
            // updates, and the popover keeps its content controller alive
            // after closing. Rebuilding on demand costs ~60 ms and keeps the
            // app completely idle (and its memory lower) while closed.
            self.popover.contentViewController = nil
            self.hosting = nil
            #if DEBUG
            NSLog("StillOn: popover content released=%@", self.popover.contentViewController == nil ? "yes" : "no")
            #endif
            NotificationCenter.default.post(name: .stillOnPopoverDidClose, object: nil)
        }
    }
}

extension Notification.Name {
    static let stillOnPopoverDidShow = Notification.Name("com.stillon.popoverDidShow")
    static let stillOnPopoverDidClose = Notification.Name("com.stillon.popoverDidClose")
}
