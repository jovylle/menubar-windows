// ListCommand.swift
// `--list`: prints the active settings that shape the strip, the detected strip region and the window
// list (in the active tab order) for each screen, then exits. Use it to check geometry and
// Accessibility without starting the UI. It is also the headless check for the built app bundle.

import AppKit
import ApplicationServices
import MenubarWindowsCore

enum ListCommand {
    static func run() {
        let settings = Settings.shared
        let trusted = AXIsProcessTrusted()
        print("\(AppInfo.displayName) \(AppInfo.version) (\(Bundle.main.bundleIdentifier ?? "no bundle"))")
        print("Accessibility trusted: \(trusted)")
        print("Tab order: \(settings.order.title)")
        print("Labels: \(settings.label.title), max tabs \(settings.maxTabs), "
            + "width \(settings.widthMode.rawValue) \(Int(settings.stripWidth))pt, align \(settings.alignment.rawValue), "
            + "tab height \(Int(settings.tabHeightPercent))%")
        print("Filters: minimized \(settings.includeMinimized ? "included" : "excluded"), "
            + "small helper windows \(settings.ignoreSmallWindows ? "ignored below \(Int(settings.smallWindowSize))pt" : "kept")")
        print("Frontmost app: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")")
        let fullScreenFrames = MenuBarGeometry.frontmostFullScreenFrames()
        let fullScreenText = fullScreenFrames.isEmpty
            ? "none"
            : fullScreenFrames.map { $0.map(describe) ?? "unknown frame" }.joined(separator: ", ")
        print("Frontmost app full-screen windows: \(fullScreenText)"
            + (settings.hideInFullScreen ? "" : " (hide in full screen is off)"))

        let windows = trusted ? WindowProvider.allWindows() : []
        if !trusted {
            print("(Accessibility not granted: window list is empty and strip titles use the fallback offset)")
        }
        let tracker = WindowOrderTracker()
        let pickerShowsNotchLabels = MenuBarGeometry.anyScreenHasNotch
        let dock = DockPrefs.read()
        let edgeNames = settings.edgeBarEdges.map(\.rawValue)
        print("Edge bars: \(edgeNames.isEmpty ? "off" : edgeNames.joined(separator: ", ")), "
            + "visibility \(settings.edgeBarVisibility.rawValue); "
            + "Dock on the \(dock.edge.rawValue) edge, auto-hide \(dock.autoHide ? "on" : "off")")

        for (index, screen) in NSScreen.screens.enumerated() {
            let uuid = Displays.uuid(of: screen)
            print("")
            print("Screen \(index): \"\(Displays.name(of: screen))\" frame \(describe(screen.frame)), "
                + "reserved menu bar \(String(format: "%.0f", MenuBarGeometry.reservedMenuBarHeight(screen)))pt, "
                + "enabled \(settings.isDisplayEnabled(uuid))")
            let placement = settings.alignment.placement(
                pickerShowsNotchLabels: pickerShowsNotchLabels,
                screenHasNotch: screen.auxiliaryTopLeftArea != nil
            )
            print("  alignment: stored \(settings.alignment.rawValue), region \(placement.region), tabs \(placement.edge.rawValue)")
            if let strip = MenuBarGeometry.freeStrip(
                on: screen,
                width: CGFloat(settings.stripWidth),
                alignment: settings.alignment,
                pickerShowsNotchLabels: pickerShowsNotchLabels,
                coverAppleMenu: settings.coverAppleMenu,
                fullScreenFrames: settings.hideInFullScreen ? fullScreenFrames : []
            ) {
                print("  strip region: \(describe(strip.frame)), \(strip.leftSource)")
            } else {
                print("  strip region: hidden (menu bar not reserved, full screen on this display, or no room)")
            }

            printEdgeBars(on: screen, settings: settings, dock: dock)

            let onScreen = WindowProvider.windows(on: screen, in: windows)
            let byID = Dictionary(onScreen.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
            let ordered = tracker
                .ordered(onScreen.map(\.snapshot), mode: settings.order, pinnedApps: settings.pinnedApps)
                .compactMap { byID[$0.windowID] }
            print("  windows (\(ordered.count)), in tab order:")
            for window in ordered {
                print("    app=\"\(window.appName)\" title=\"\(window.title)\" label=\"\(window.label(settings.label))\" "
                    + "focused=\(window.isFocused) minimized=\(window.isMinimized) id=\(window.windowID) pid=\(window.pid)")
            }
        }
    }

    /// One line per enabled edge bar: its region, or why it is skipped.
    private static func printEdgeBars(on screen: NSScreen, settings: Settings, dock: DockPrefs) {
        guard !settings.edgeBarEdges.isEmpty else { return }
        print("  visible frame: \(describe(screen.visibleFrame))")
        for plan in EdgeBarPlan.make(edges: settings.edgeBarEdges, screen: screen, dock: dock) {
            if let reason = plan.skipReason {
                print("  edge bar \(plan.edge.rawValue): skipped, \(reason)")
            } else if let region = plan.region {
                print("  edge bar \(plan.edge.rawValue): region \(describe(region))")
            } else {
                print("  edge bar \(plan.edge.rawValue): no room on this display")
            }
        }
    }

    private static func describe(_ rect: NSRect) -> String {
        String(format: "x=%.0f y=%.0f w=%.0f h=%.0f", rect.minX, rect.minY, rect.width, rect.height)
    }
}
