import AppKit
import SwiftUI

final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let viewModel = QuotaViewModel()
    private var panel: WidgetPanel?
    private var dashboardWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var hostingController: NSHostingController<AnyView>?

    private enum PosKeys {
        static let originX = "QuotaWidget.windowOriginX"
        static let originY = "QuotaWidget.windowOriginY"
    }

    nonisolated static let openDashboardNotification = Notification.Name("com.local.quotawidget.openDashboard")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchedInBackground = CommandLine.arguments.contains("--background")

        setupMainMenu()
        setupCallbacks()
        setupWidgetPanel()
        applyMenuBarVisibility(viewModel.showMenuBarIcon)
        applyAppearance(viewModel.appearance)

        if viewModel.showFloatingWidget {
            panel?.orderFrontRegardless()
        }

        if launchedInBackground {
            NSApp.setActivationPolicy(.accessory)
        } else {
            openDashboardWindow()
        }

        // Kick off initial live fetch
        viewModel.refreshNow()

        // Re-clamp widget if display configuration changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Immediately refresh when Mac wakes from sleep so WidgetKit never stays stale
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        // Listen for secondary launch requests to reopen dashboard
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleOpenDashboardNotification),
            name: Self.openDashboardNotification,
            object: nil
        )
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openDashboardWindow()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.host == "dashboard" || url.host == "open" {
                openDashboardWindow()
            } else {
                // Triggered when clicking the native macOS Desktop Widget (`quotawidget://refresh`)
                viewModel.refreshNow()
            }
        }
    }

    @objc private func handleOpenDashboardNotification() {
        openDashboardWindow()
    }

    @objc private func systemDidWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.viewModel.refreshNow()
        }
    }

    // MARK: - Main App Menu (Keyboard Shortcuts ⌘W, ⌘R, ⌘Q)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "AI Quotas")
        appMenu.addItem(withTitle: "打开管理界面", action: #selector(menuOpenDashboard), keyEquivalent: ",")
        appMenu.addItem(withTitle: "立即同步额度", action: #selector(menuRefresh), keyEquivalent: "r")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 AI Quotas", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 AI Quotas", action: #selector(menuQuit), keyEquivalent: "q")
        for item in appMenu.items where item.action == #selector(menuOpenDashboard) || item.action == #selector(menuRefresh) || item.action == #selector(menuQuit) {
            item.target = self
        }
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupCallbacks() {
        viewModel.onPinModeChanged = { [weak self] mode in
            self?.applyPinMode(mode)
            self?.rebuildStatusMenu()
        }
        viewModel.onAppearanceChanged = { [weak self] style in
            self?.applyAppearance(style)
            self?.rebuildStatusMenu()
        }
        viewModel.onLockChanged = { [weak self] locked in
            self?.panel?.isMovableByWindowBackground = !locked
            self?.rebuildStatusMenu()
        }
        viewModel.onShowMenuBarIconChanged = { [weak self] visible in
            self?.applyMenuBarVisibility(visible)
        }
        viewModel.onShowFloatingWidgetChanged = { [weak self] visible in
            self?.applyFloatingWidgetVisibility(visible)
        }
        viewModel.onSummaryUpdated = { [weak self] in
            self?.updateStatusItemTitle()
            self?.rebuildStatusMenu()
            self?.resizePanelToFitContent()
        }
    }

    // MARK: - Native Management Dashboard Window

    func openDashboardWindow() {
        if dashboardWindow == nil {
            let dashboardView = DashboardWindowView(
                viewModel: viewModel,
                onResetWidgetPosition: { [weak self] in self?.resetPositionToTopRight() },
                onQuit: { NSApp.terminate(nil) }
            )
            let controller = NSHostingController(rootView: dashboardView)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "AI Quotas"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = false
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 660, height: 480)
            window.contentViewController = controller
            window.delegate = self
            window.center()
            self.dashboardWindow = window
            applyAppearance(viewModel.appearance)
        }

        NSApp.setActivationPolicy(.regular)
        dashboardWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Floating Desktop Widget Panel

    private func setupWidgetPanel() {
        let rootView = QuotaWidgetView(
            viewModel: viewModel,
            onOpenDashboard: { [weak self] in self?.openDashboardWindow() },
            onResetPosition: { [weak self] in self?.resetPositionToTopRight() },
            onHideWidget: { [weak self] in self?.viewModel.showFloatingWidget = false },
            onQuit: { NSApp.terminate(nil) }
        )

        let controller = NSHostingController(rootView: AnyView(rootView))
        self.hostingController = controller

        let initialSize = NSSize(width: 348, height: 168)

        let panel = WidgetPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = controller
        panel.setContentSize(initialSize)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = !viewModel.isPositionLocked
        panel.delegate = self

        self.panel = panel
        applyPinMode(viewModel.pinMode)
        restoreOrPlaceDefaultPosition()
        resizePanelToFitContent()
    }

    private func applyPinMode(_ mode: WidgetPinMode) {
        guard let panel = panel else { return }
        switch mode {
        case .desktop:
            let desktopIconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
            panel.level = NSWindow.Level(rawValue: desktopIconLevel + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        case .floating:
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        case .normal:
            panel.level = .normal
            panel.collectionBehavior = [.canJoinAllSpaces, .managed]
        }
    }

    private func applyAppearance(_ style: WidgetAppearance) {
        switch style {
        case .system:
            NSApp.appearance = nil
            panel?.appearance = nil
            dashboardWindow?.appearance = nil
        case .dark:
            let dark = NSAppearance(named: .darkAqua)
            NSApp.appearance = dark
            panel?.appearance = dark
            dashboardWindow?.appearance = dark
        case .light:
            let light = NSAppearance(named: .aqua)
            NSApp.appearance = light
            panel?.appearance = light
            dashboardWindow?.appearance = light
        }
    }

    private func applyFloatingWidgetVisibility(_ visible: Bool) {
        if visible {
            panel?.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
        rebuildStatusMenu()
    }

    private func resizePanelToFitContent() {
        guard let panel = panel else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let hasArk = self.viewModel.showArkQuota && (self.viewModel.ark?.mainWindow.remainingPercent != nil || self.viewModel.ark?.shortWindow.remainingPercent != nil)
            let targetWidth: CGFloat = hasArk ? 388 : 348
            let targetHeight: CGFloat = 168
            let oldFrame = panel.frame
            if abs(oldFrame.height - targetHeight) > 1 || abs(oldFrame.width - targetWidth) > 1 {
                let newOriginX = oldFrame.maxX - targetWidth
                let newOriginY = oldFrame.maxY - targetHeight
                let targetFrame = NSRect(x: newOriginX, y: newOriginY, width: targetWidth, height: targetHeight)
                let clamped = self.clampFrameToVisibleScreen(targetFrame)
                panel.setFrame(clamped, display: true, animate: false)
                self.saveWindowOrigin()
            }
        }
    }

    private func restoreOrPlaceDefaultPosition() {
        guard let panel = panel else { return }
        let defaults = UserDefaults.standard
        if defaults.object(forKey: PosKeys.originX) != nil,
           defaults.object(forKey: PosKeys.originY) != nil {
            let savedOrigin = NSPoint(
                x: defaults.double(forKey: PosKeys.originX),
                y: defaults.double(forKey: PosKeys.originY)
            )
            let frame = NSRect(origin: savedOrigin, size: panel.frame.size)
            if isFrameFullyVisibleOnAnyScreen(frame) {
                panel.setFrameOrigin(savedOrigin)
                return
            }
        }
        resetPositionToTopRight()
    }

    private func resetPositionToTopRight() {
        guard let panel = panel, let screen = NSScreen.screens.first ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let width: CGFloat = 348
        let height: CGFloat = 168
        let margin: CGFloat = 24
        let x = visible.maxX - width - margin
        let y = visible.maxY - height - margin
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true, animate: false)
        saveWindowOrigin()
    }

    private func isFrameFullyVisibleOnAnyScreen(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { screen in
            let intersection = screen.visibleFrame.intersection(frame)
            return intersection.width >= frame.width * 0.9 && intersection.height >= frame.height * 0.9
        }
    }

    private func clampFrameToVisibleScreen(_ frame: NSRect) -> NSRect {
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
            ?? NSScreen.screens.first
            ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return frame }
        let margin: CGFloat = 12
        let minX = visible.minX + margin
        let maxX = max(minX, visible.maxX - frame.width - margin)
        let minY = visible.minY + margin
        let maxY = max(minY, visible.maxY - frame.height - margin)
        return NSRect(
            x: min(max(frame.origin.x, minX), maxX),
            y: min(max(frame.origin.y, minY), maxY),
            width: frame.width,
            height: frame.height
        )
    }

    @objc private func screenParametersDidChange() {
        guard let panel = panel else { return }
        if !isFrameFullyVisibleOnAnyScreen(panel.frame) {
            panel.setFrame(clampFrameToVisibleScreen(panel.frame), display: true, animate: false)
            saveWindowOrigin()
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let win = notification.object as? NSWindow, win === panel else { return }
        saveWindowOrigin()
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow, win === dashboardWindow else { return }
        // Hide Dock icon again when management window closes so background sync stays unobtrusive
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func saveWindowOrigin() {
        guard let origin = panel?.frame.origin else { return }
        UserDefaults.standard.set(Double(origin.x), forKey: PosKeys.originX)
        UserDefaults.standard.set(Double(origin.y), forKey: PosKeys.originY)
    }

    // MARK: - Optional Menu Bar Status Item

    private func applyMenuBarVisibility(_ visible: Bool) {
        if visible {
            if statusItem == nil {
                setupStatusBar()
            } else {
                updateStatusItemTitle()
                rebuildStatusMenu()
            }
        } else {
            if let existing = statusItem {
                NSStatusBar.system.removeStatusItem(existing)
                statusItem = nil
            }
        }
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let icon = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "AI Quotas")
            icon?.isTemplate = true
            button.image = icon
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        }
        self.statusItem = item
        updateStatusItemTitle()
        rebuildStatusMenu()
    }

    private func updateStatusItemTitle() {
        statusItem?.button?.title = viewModel.menuBarSummaryTitle
    }

    private func rebuildStatusMenu() {
        guard statusItem != nil else { return }
        let menu = NSMenu()

        // Live summary header items
        if let ag = viewModel.antigravity, !ag.groups.isEmpty {
            let agTitle = ag.formattedPlan.map { "Antigravity (\($0))" } ?? "Antigravity"
            let header = NSMenuItem(title: agTitle, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for (idx, group) in ag.groups.enumerated() {
                let isClaude = group.name.lowercased().contains("claude") || group.name.lowercased().contains("gpt") || idx == 1
                let label = isClaude ? "Claude" : "Gemini"
                let text = "  \(label)   5h: \(group.fiveHour.formattedPercent) (\(group.fiveHour.formattedResetCountdown()))  ·  1w: \(group.weekly.formattedPercent) (\(group.weekly.formattedResetCountdown()))"
                let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                line.isEnabled = false
                menu.addItem(line)
            }
        }

        if let cx = viewModel.codex {
            let title = cx.formattedPlan.map { "Codex (\($0))" } ?? "Codex"
            let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            let text = "  5h: \(cx.fiveHour.formattedPercent) (\(cx.fiveHour.formattedResetCountdown()))  ·  1w: \(cx.weekly.formattedPercent) (\(cx.weekly.formattedResetCountdown()))"
            let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
            if let cr = cx.formattedCredits {
                let crItem = NSMenuItem(title: "  余额: \(cr)", action: nil, keyEquivalent: "")
                crItem.isEnabled = false
                menu.addItem(crItem)
            }
        }

        if viewModel.showArkQuota, let ak = viewModel.ark,
           ak.mainWindow.remainingPercent != nil || ak.shortWindow.remainingPercent != nil {
            let title = ak.formattedBadge.map { "Ark Agent Plan (\($0))" } ?? "Ark Agent Plan"
            let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            let text = "  \(ak.mainWindow.label): \(ak.mainWindow.formattedPercent) (\(ak.mainWindow.formattedResetCountdown()))"
            let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
            if let bal = ak.formattedBalanceSummary {
                let balItem = NSMenuItem(title: "  余额: \(bal)", action: nil, keyEquivalent: "")
                balItem.isEnabled = false
                menu.addItem(balItem)
            }
        }

        menu.addItem(.separator())

        let openDashItem = NSMenuItem(title: "打开管理界面...", action: #selector(menuOpenDashboard), keyEquivalent: ",")
        openDashItem.target = self
        menu.addItem(openDashItem)

        let refreshItem = NSMenuItem(title: "立即刷新额度", action: #selector(menuRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let toggleVis = NSMenuItem(
            title: viewModel.showFloatingWidget ? "隐藏独立桌面卡片" : "显示独立桌面卡片",
            action: #selector(menuToggleVisibility),
            keyEquivalent: ""
        )
        toggleVis.target = self
        menu.addItem(toggleVis)

        // Auto-refresh interval submenu
        let currentMins = max(1, viewModel.refreshIntervalSeconds / 60)
        let intervalMenuItem = NSMenuItem(title: "自动定时同步（每 \(currentMins) 分钟）", action: nil, keyEquivalent: "")
        let intervalSub = NSMenu()
        for secs in [60, 180, 300, 600] {
            let item = NSMenuItem(title: "每 \(secs / 60) 分钟", action: #selector(menuSelectRefreshInterval(_:)), keyEquivalent: "")
            item.target = self
            item.tag = secs
            item.state = (viewModel.refreshIntervalSeconds == secs) ? .on : .off
            intervalSub.addItem(item)
        }
        intervalMenuItem.submenu = intervalSub
        menu.addItem(intervalMenuItem)

        let barTextItem = NSMenuItem(title: "菜单栏显示百分比", action: #selector(menuToggleBarText), keyEquivalent: "")
        barTextItem.target = self
        barTextItem.state = viewModel.showMenuBarText ? .on : .off
        menu.addItem(barTextItem)

        let hideBarIconItem = NSMenuItem(title: "隐藏状态栏图标", action: #selector(menuHideBarIcon), keyEquivalent: "")
        hideBarIconItem.target = self
        menu.addItem(hideBarIconItem)

        let loginItem = NSMenuItem(title: "开机自动后台同步", action: #selector(menuToggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = viewModel.launchAtLogin ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 AI Quotas", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func menuOpenDashboard() {
        openDashboardWindow()
    }

    @objc private func menuRefresh() {
        viewModel.refreshNow()
    }

    @objc private func menuToggleVisibility() {
        viewModel.showFloatingWidget.toggle()
    }

    @objc private func menuSelectRefreshInterval(_ sender: NSMenuItem) {
        if sender.tag >= 60 {
            viewModel.refreshIntervalSeconds = sender.tag
            rebuildStatusMenu()
        }
    }

    @objc private func menuToggleBarText() {
        viewModel.showMenuBarText.toggle()
    }

    @objc private func menuHideBarIcon() {
        viewModel.showMenuBarIcon = false
    }

    @objc private func menuToggleLaunchAtLogin() {
        viewModel.launchAtLogin.toggle()
        rebuildStatusMenu()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
