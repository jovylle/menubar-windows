// TabMenu.swift
// The right-click menu of a tab and the "+N" overflow menu, shared by the menu bar strip (StripContentView)
// and the edge bars (EdgeBarView). One object per bar; it sends every choice to StripActions.
//
// Gotchas:
// - Menu items hold their window in representedObject (a box), because NSMenuItem cannot carry a struct.
// - Rename runs its modal prompt after the menu has closed, not inside the menu's tracking loop.
// - The strip's menu ends with Quit; the edge bars' does not, so the app is not quit from a screen edge by mistake.

import AppKit

final class TabMenu: NSObject {
    weak var actions: StripActions?

    func contextMenu(for window: WindowInfo?, includeQuit: Bool) -> NSMenu {
        let menu = NSMenu()
        for seconds in actions?.hideDurations ?? Settings.Defaults.hideDurations {
            menu.addItem(item("Hide for \(Self.describe(seconds: seconds))", #selector(hideRequested(_:)), tag: seconds))
        }
        if let window {
            menu.addItem(.separator())
            let pinned = actions?.isPinned(window) ?? false
            menu.addItem(item(pinned ? "Unpin \(window.appName)" : "Pin \(window.appName) to the front", #selector(pinRequested(_:)), window: window))
            menu.addItem(item("Rename Tab…", #selector(renameRequested(_:)), window: window))
            if actions?.isRenamed(window) ?? false {
                menu.addItem(item("Reset Name", #selector(resetNameRequested(_:)), window: window))
            }
            menu.addItem(item("Close window", #selector(closeRequested(_:)), window: window))
            if !window.isMinimized {
                menu.addItem(item("Minimize window", #selector(minimizeRequested(_:)), window: window))
            }
        }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(settingsRequested(_:))))
        menu.addItem(item("Diagnostics…", #selector(diagnosticsRequested(_:))))
        menu.addItem(item("Report a Problem…", #selector(reportRequested(_:))))
        if includeQuit {
            let quit = NSMenuItem(
                title: "Quit \(AppInfo.displayName)",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: ""
            )
            quit.target = NSApp
            menu.addItem(quit)
        }
        return menu
    }

    /// A menu of the windows that did not get a tab. Choosing one raises it.
    func overflowMenu(_ models: [PillModel]) -> NSMenu {
        let menu = NSMenu()
        for model in models {
            let entry = NSMenuItem(title: model.accessibilityText, action: #selector(overflowChosen(_:)), keyEquivalent: "")
            entry.target = self
            entry.image = model.icon
            entry.state = model.isActive ? .on : .off
            entry.representedObject = ActionBox(model.action)
            menu.addItem(entry)
        }
        return menu
    }

    static func describe(seconds: Int) -> String {
        if seconds >= 60, seconds % 60 == 0 {
            let minutes = seconds / 60
            return minutes == 1 ? "1 minute" : "\(minutes) minutes"
        }
        return seconds == 1 ? "1 second" : "\(seconds) seconds"
    }

    private func item(_ title: String, _ action: Selector, tag: Int = 0, window: WindowInfo? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        if let window { item.representedObject = WindowBox(window) }
        return item
    }

    private final class WindowBox {
        let window: WindowInfo
        init(_ window: WindowInfo) { self.window = window }
    }

    private final class ActionBox {
        let action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
    }

    private func window(of sender: NSMenuItem) -> WindowInfo? {
        (sender.representedObject as? WindowBox)?.window
    }

    @objc private func hideRequested(_ sender: NSMenuItem) {
        actions?.hideStrips(for: TimeInterval(sender.tag))
    }

    @objc private func pinRequested(_ sender: NSMenuItem) {
        if let window = window(of: sender) { actions?.togglePin(window) }
    }

    @objc private func renameRequested(_ sender: NSMenuItem) {
        guard let window = window(of: sender) else { return }
        DispatchQueue.main.async { [weak self] in self?.actions?.renameTab(window) }
    }

    @objc private func resetNameRequested(_ sender: NSMenuItem) {
        if let window = window(of: sender) { actions?.resetTabName(window) }
    }

    @objc private func closeRequested(_ sender: NSMenuItem) {
        if let window = window(of: sender) { actions?.close(window) }
    }

    @objc private func minimizeRequested(_ sender: NSMenuItem) {
        if let window = window(of: sender) { actions?.minimize(window) }
    }

    @objc private func settingsRequested(_ sender: NSMenuItem) {
        actions?.openSettings()
    }

    @objc private func diagnosticsRequested(_ sender: NSMenuItem) {
        actions?.openDiagnostics()
    }

    @objc private func reportRequested(_ sender: NSMenuItem) {
        actions?.openReport()
    }

    @objc private func overflowChosen(_ sender: NSMenuItem) {
        (sender.representedObject as? ActionBox)?.action()
    }
}
