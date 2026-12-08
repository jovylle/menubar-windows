// AppDelegate.swift
// Owns one StripPanel per screen, the tab order tracker, and two timers:
//   0.5s  refresh: strip region, show/hide, and tab contents for each screen
//   2.0s  Accessibility permission poll
// Panels are rebuilt on NSApplication.didChangeScreenParametersNotification. Everything is refreshed
// when another app activates and whenever a setting changes (Settings.didChange), so settings apply live.
//
// Gotchas:
// - Without Accessibility permission the window list is empty. The onboarding window explains why and
//   links to System Settings. Screen 0 also shows one "Grant Accessibility access" pill as a fallback
//   in case that window was closed; clicking it reopens onboarding.
// - The system Accessibility prompt is NOT shown at launch (onboarding replaces it). Onboarding's
//   button calls AXIsProcessTrustedWithOptions with the prompt once, which also adds the app to the
//   list in System Settings, then opens the pane.
// - There is no Dock icon and no status item by design, so opening the app again (double-click in
//   Finder, Spotlight) goes through applicationShouldHandleReopen, which opens Settings.
// - The order tracker is fed every refresh (first-seen order, focus changes) and by NSWorkspace
//   activation. It forgets a window only when CGWindowList no longer lists it at all, so a window on
//   another Space keeps its slot.
// - In Automatic width the panel is trimmed to the tabs, so the update must run before the frame is set.
// - Dragging a tab (manual order) seeds the manual order from the tabs on screen when the mode is not
//   already Custom, then applies the move and switches the mode to Custom. The manual order is memory
//   only, so it resets on restart. Other screens keep their relative manual order.
// - Demo mode (DemoMode.swift) swaps the window source for invented windows and turns close, minimize
//   and raise into no-ops. Every demo branch checks DemoMode.isOn, so the normal path is unchanged.
// - Full screen is per display. Each refresh reads the frontmost app's full-screen windows once, and each
//   screen hides its strip only when one of them sits on that screen. The other displays keep their tabs.
// - Edge bars (EdgeBarController) are refreshed at the end of every refresh() from the same window list and
//   order as the strips. They are off by default (mw.edgeBarEdges is empty). Hide for… hides them too.
// - Custom tab names (Rename Tab…) live in tabNames, in memory only, keyed by window ID. They are pruned with
//   the order tracker and reset on restart. A name replaces the label only; the window title is unchanged.

import AppKit
import Combine
import MenubarWindowsCore

final class AppDelegate: NSObject, NSApplicationDelegate, StripActions {
    private struct ScreenStrip {
        let screen: NSScreen
        let displayID: String
        let panel: StripPanel
    }

    private let settings = Settings.shared
    private let tracker = WindowOrderTracker()
    /// Custom tab names from "Rename Tab…". Memory only, like the tracker's manual order.
    private var tabNames = TabNameOverrides()
    private var strips: [ScreenStrip] = []
    private var trusted = false
    /// Whether Accessibility was already granted when the app started. Gates the relaunch after a grant
    /// and tells Diagnostics a grant arrived while running.
    private var launchedTrusted = false
    private var timers: [Timer] = []
    private var cancellables: Set<AnyCancellable> = []
    /// While set to a future date, every strip stays hidden so the menu titles underneath can be used.
    private var hiddenUntil: Date?
    private var lastFocusedID: CGWindowID?
    private var refreshCount = 0
    private var iconCache: [pid_t: NSImage] = [:]
    private var demoBackdrop: DemoBackdrop?
    private let edgeBars = EdgeBarController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        // Testing aid: `-mw.debugAppearance dark` (or light) forces an appearance for one run, so tab
        // colors and Settings can be checked without changing the system appearance.
        switch UserDefaults.standard.string(forKey: "mw.debugAppearance") {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        trusted = DemoMode.isOn || AXIsProcessTrusted()
        edgeBars.actions = self
        launchedTrusted = trusted
        DiagnosticsWindowController.provider = { [weak self] in self?.diagnosticsSnapshot() ?? DiagnosticsSnapshot() }
        if DemoMode.isOn {
            DemoMode.applyAppIcon()
            // Feed the fake windows one at a time so the automatic order is the DemoData order.
            for snapshot in DemoMode.snapshots { tracker.observe([snapshot]) }
            if DemoMode.showsBackdrop { demoBackdrop = DemoBackdrop() }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        settings.didChange
            .sink { [weak self] in self?.settingsChanged() }
            .store(in: &cancellables)

        timers = [
            Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                self?.refresh()
            },
            Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                self?.checkPermission()
            }
        ]

        if let look = DemoMode.look { settings.apply(look) }
        rebuildPanels()
        if DemoMode.showOnboardingAtLaunch || (!DemoMode.isOn && (!trusted || !settings.hasCompletedOnboarding)) {
            OnboardingWindowController.shared.show()
        }
        if DemoMode.openSettingsAtLaunch {
            openSettings()
        }
        if DemoMode.openDiagnosticsAtLaunch {
            openDiagnostics()
        }
        if DemoMode.openReportAtLaunch {
            openReport()
        }
        if DemoMode.isOn, DemoMode.openSettingsAtLaunch || DemoMode.showOnboardingAtLaunch || DemoMode.openDiagnosticsAtLaunch
            || DemoMode.openReportAtLaunch {
            // Activation is cooperative on macOS 14+ and the first request may be declined.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { AppActivation.bringToFront() }
        }
        if DemoMode.isOn, let index = DemoMode.menuTabIndex {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.strips.first?.panel.content.showContextMenu(forTabAt: index)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !AXIsProcessTrusted() {
            OnboardingWindowController.shared.show()
        } else if settings.showSettingsOnReopen {
            openSettings()
        }
        return false
    }

    @objc private func screensChanged(_ notification: Notification) {
        rebuildPanels()
    }

    @objc private func appActivated(_ notification: Notification) {
        if trusted, !DemoMode.isOn,
           let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           let focused = WindowProvider.focusedWindowID(pid: app.processIdentifier) {
            noteFocus(focused)
        }
        refresh()
        // The new app's menu titles reach Accessibility a moment after activation, so measure again.
        for delay in [0.15, 0.4, 0.9] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.refresh()
            }
        }
    }

    private func settingsChanged() {
        strips.forEach { $0.panel.content.invalidate() }
        edgeBars.invalidate()
        refresh()
    }

    private func rebuildPanels() {
        strips.forEach { $0.panel.orderOut(nil) }
        strips = NSScreen.screens.map {
            ScreenStrip(screen: $0, displayID: Displays.uuid(of: $0), panel: StripPanel())
        }
        for strip in strips {
            strip.panel.content.actions = self
        }
        refresh()
    }

    private func noteFocus(_ windowID: CGWindowID) {
        guard windowID != lastFocusedID else { return }
        lastFocusedID = windowID
        tracker.noteFocused(windowID)
    }

    // MARK: Refresh

    private func refresh() {
        if let until = hiddenUntil {
            if Date() < until {
                strips.forEach { $0.panel.orderOut(nil) }
                edgeBars.update(displays: [], suppressed: true, fullScreenFrames: [])
                return
            }
            hiddenUntil = nil
        }

        let windows = DemoMode.isOn ? DemoMode.windows : (trusted ? WindowProvider.allWindows() : [])
        if let focused = windows.first(where: \.isFocused) {
            noteFocus(focused.windowID)
        }
        tracker.observe(windows.map(\.snapshot))
        refreshCount += 1
        if refreshCount % 20 == 0, !DemoMode.isOn {
            let alive = WindowProvider.aliveWindowIDs()
            tracker.prune(keeping: alive)
            tabNames.prune(keeping: alive)
            if iconCache.count > 200 { iconCache.removeAll() }
        }

        let pickerShowsNotchLabels = MenuBarGeometry.anyScreenHasNotch
        // Read once per pass, shared by every screen: each screen decides for itself (see FullScreenRule).
        let fullScreenFrames = settings.hideInFullScreen ? MenuBarGeometry.frontmostFullScreenFrames() : []
        for (index, strip) in strips.enumerated() {
            guard settings.isDisplayEnabled(strip.displayID),
                  let region = MenuBarGeometry.freeStrip(
                      on: strip.screen,
                      width: CGFloat(settings.stripWidth),
                      alignment: settings.alignment,
                      pickerShowsNotchLabels: pickerShowsNotchLabels,
                      coverAppleMenu: settings.coverAppleMenu,
                      fullScreenFrames: fullScreenFrames
                  ) else {
                strip.panel.orderOut(nil)
                continue
            }

            var models: [PillModel] = []
            var overflow: [PillModel] = []
            if !trusted {
                if index == 0 { models = [permissionPill] }
            } else {
                let candidates = DemoMode.isOn
                    ? (index == 0 ? windows : [])
                    : WindowProvider.windows(on: strip.screen, in: windows)
                let onScreen = orderedWindows(candidates)
                if !(settings.hideWhenSingleWindow && onScreen.count <= 1) {
                    let all = onScreen.map(pillModel(for:))
                    let limit = settings.maxTabs
                    models = Array(all.prefix(limit))
                    overflow = Array(all.dropFirst(limit))
                }
            }

            guard !models.isEmpty else {
                strip.panel.orderOut(nil)
                continue
            }
            strip.panel.content.update(models, overflow: overflow, options: .current(edge: region.anchor))
            let width = strip.panel.content.preferredWidth(maximum: region.frame.width)
            let fills = StripFill.fillsRegion(tabCount: models.count)
            let frame = region.panelFrame(contentWidth: width, mode: settings.widthMode, fills: fills)
            if strip.panel.frame != frame {
                strip.panel.setFrame(frame, display: true)
            }
            if let demoBackdrop, index == 0 {
                demoBackdrop.follow(frame)
            }
            if !strip.panel.isVisible {
                strip.panel.orderFrontRegardless()
            }
        }
        refreshEdgeBars(windows: windows, fullScreenFrames: fullScreenFrames)
    }

    /// The edge bars (left, right, bottom) show the same windows in the same order as the menu bar strip
    /// of the same display. The controller decides layout, placement and, in hover mode, visibility.
    private func refreshEdgeBars(windows: [WindowInfo], fullScreenFrames: [CGRect?]) {
        guard !settings.edgeBarEdges.isEmpty else {
            edgeBars.update(displays: [], suppressed: false, fullScreenFrames: [])
            return
        }
        let displays = strips.enumerated().map { index, strip -> EdgeBarController.Display in
            var models: [PillModel] = []
            if trusted {
                let candidates = DemoMode.isOn
                    ? (index == 0 ? windows : [])
                    : WindowProvider.windows(on: strip.screen, in: windows)
                let onScreen = orderedWindows(candidates)
                if !(settings.hideWhenSingleWindow && onScreen.count <= 1) {
                    models = onScreen.map(pillModel(for:))
                }
            }
            return EdgeBarController.Display(screen: strip.screen, displayID: strip.displayID, models: models)
        }
        edgeBars.update(displays: displays, suppressed: false, fullScreenFrames: fullScreenFrames)
    }

    private func orderedWindows(_ windows: [WindowInfo]) -> [WindowInfo] {
        let byID = Dictionary(windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = TabOrdering.order(
            tracker.withFocusTimes(windows.map(\.snapshot)),
            mode: settings.order,
            firstSeen: tracker.firstSeen,
            pinnedApps: settings.pinnedApps,
            manualOrder: tracker.manualOrder
        )
        return ordered.compactMap { byID[$0.windowID] }
    }

    private func pillModel(for window: WindowInfo) -> PillModel {
        if DemoMode.isOn { return demoPillModel(for: window) }
        return PillModel(
            key: String(window.windowID),
            text: window.label(settings.label, customName: tabNames.name(for: window.windowID)),
            accessibilityText: TabLabel.accessibilityText(appName: window.appName, title: window.title),
            icon: settings.tabParts.showsIcon ? appIcon(pid: window.pid) : nil,
            isActive: window.isFocused,
            isMinimized: window.isMinimized,
            window: window,
            action: { [weak self] in
                self?.noteFocus(window.windowID)
                WindowRaiser.raise(window)
            },
            middleClick: { [weak self] in self?.close(window) }
        )
    }

    /// A fake tab: clicking only moves the active marker; nothing touches a real window.
    private func demoPillModel(for window: WindowInfo) -> PillModel {
        PillModel(
            key: String(window.windowID),
            text: window.label(settings.label, customName: tabNames.name(for: window.windowID)),
            accessibilityText: TabLabel.accessibilityText(appName: window.appName, title: window.title),
            icon: settings.tabParts.showsIcon ? DemoMode.icon(appKey: window.appKey) : nil,
            isActive: window.isFocused,
            window: window,
            action: { [weak self] in
                DemoMode.activate(window.windowID)
                self?.noteFocus(window.windowID)
                self?.refresh()
            }
        )
    }

    private var permissionPill: PillModel {
        PillModel(
            key: "grant-accessibility",
            text: "Grant Accessibility access",
            accessibilityText: "Grant Accessibility access. Opens setup.",
            icon: nil,
            isActive: false,
            action: { OnboardingWindowController.shared.show() }
        )
    }

    private func appIcon(pid: pid_t) -> NSImage? {
        if let cached = iconCache[pid] { return cached }
        guard let icon = NSRunningApplication(processIdentifier: pid)?.icon?.copy() as? NSImage else {
            return nil
        }
        icon.size = NSSize(width: StripLayout.iconSize, height: StripLayout.iconSize)
        iconCache[pid] = icon
        return icon
    }

    private func checkPermission() {
        guard !DemoMode.isOn else { return }
        let nowTrusted = AXIsProcessTrusted()
        guard nowTrusted != trusted else { return }
        trusted = nowTrusted
        strips.forEach { $0.panel.content.invalidate() }
        edgeBars.invalidate()
        refresh()
        relaunchIfGrantArrived()
    }

    /// A process that gains Accessibility while running can read incomplete window lists until it restarts,
    /// so restart once (see GrantRelaunch for the loop guard). The grant ends the first-run guide, so the
    /// new copy does not show it again.
    private func relaunchIfGrantArrived() {
        let last = settings.lastGrantRelaunch > 0 ? Date(timeIntervalSince1970: settings.lastGrantRelaunch) : nil
        guard GrantRelaunch.shouldRelaunch(
            launchedTrusted: launchedTrusted, trustedNow: trusted, isBundled: AppInfo.isBundled,
            isDemo: DemoMode.isOn, lastRelaunch: last, now: Date()
        ) else { return }
        settings.lastGrantRelaunch = Date().timeIntervalSince1970
        settings.hasCompletedOnboarding = true
        AppRelauncher.relaunch()
    }

    // MARK: StripActions

    var hideDurations: [Int] { settings.hideDurations }

    func hideStrips(for seconds: TimeInterval) {
        hiddenUntil = Date().addingTimeInterval(seconds)
        refresh()
    }

    func isPinned(_ window: WindowInfo) -> Bool { settings.isPinned(window.appKey) }

    func togglePin(_ window: WindowInfo) { settings.togglePin(window.appKey) }

    func isRenamed(_ window: WindowInfo) -> Bool { tabNames.name(for: window.windowID) != nil }

    func renameTab(_ window: WindowInfo) {
        let prefill = TabLabel.renamePrefill(
            appName: window.appName, title: window.title, mode: settings.label,
            customName: tabNames.name(for: window.windowID)
        )
        guard let typed = TabRenamePrompt.ask(prefill: prefill) else { return }
        // Accepting the text the prompt started with changes nothing. Otherwise an untouched prompt would
        // freeze a label that should keep following the window title.
        guard TabNameOverrides.clean(typed) != TabNameOverrides.clean(prefill) else { return }
        tabNames.rename(window.windowID, to: typed)
        refresh()
    }

    func resetTabName(_ window: WindowInfo) {
        tabNames.reset(window.windowID)
        refresh()
    }

    func close(_ window: WindowInfo) {
        guard !DemoMode.isOn else { return }
        WindowRaiser.close(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.refresh() }
    }

    func minimize(_ window: WindowInfo) {
        guard !DemoMode.isOn else { return }
        WindowRaiser.minimize(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.refresh() }
    }

    func openSettings() {
        SettingsWindowController.shared.show()
    }

    func openDiagnostics() {
        DiagnosticsWindowController.shared.show()
    }

    func openReport() {
        ReportWindowController.shared.show()
    }

    private func diagnosticsSnapshot() -> DiagnosticsSnapshot {
        let states = strips.map {
            DiagnosticsCollector.StripState(
                screen: $0.screen, panelVisible: $0.panel.isVisible, panelLevelOK: $0.panel.level == .popUpMenu
            )
        }
        let remaining = hiddenUntil.map { Int($0.timeIntervalSinceNow.rounded(.up)) }
        return DiagnosticsCollector.collect(strips: states, launchedTrusted: launchedTrusted, hiddenFor: remaining)
    }

    func moveTab(from: Int, to: Int, shown: [UInt32]) {
        if settings.order != .manual {
            // Seed from the order on screen: forget any stale manual order from an earlier session.
            tracker.resetManualOrder()
            settings.order = .manual
        }
        tracker.moveManual(from: from, to: to, visible: shown)
        refresh()
    }
}

/// A minimal main menu. Accessory apps never show it, but it provides the standard key equivalents
/// (Cmd-W, Cmd-Q, Cmd-C, Cmd-V, Cmd-,) while Settings or onboarding is the key window.
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: AppInfo.displayName)
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(AppDelegate.openSettingsAction(_:)), keyEquivalent: ",")
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem(title: "Diagnostics…", action: #selector(AppDelegate.openDiagnosticsAction(_:)), keyEquivalent: ""))
        appMenu.addItem(NSMenuItem(title: "Report a Problem…", action: #selector(AppDelegate.openReportAction(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit \(AppInfo.displayName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        return main
    }
}

extension AppDelegate {
    @objc func openSettingsAction(_ sender: Any?) {
        openSettings()
    }

    @objc func openDiagnosticsAction(_ sender: Any?) {
        openDiagnostics()
    }

    @objc func openReportAction(_ sender: Any?) {
        openReport()
    }
}
