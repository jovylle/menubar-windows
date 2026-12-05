// DiagnosticsCollector.swift
// Reads live state into a DiagnosticsSnapshot (Core turns it into findings and text). Used by the
// Diagnostics window, by `--diagnose` and later by Report a problem.
//
// Gotchas:
// - It only reads. It never starts a prompt, moves a window or changes a setting.
// - The snapshot has no window titles, app names or display names, so nothing here may add them. Windows
//   are counted, displays are numbered.
// - "Windows the system sees" comes from CGWindowList (layer 0, on screen, not ours, at least 100 pt).
//   Bounds, layer and owner pid need no extra permission. Zero from Accessibility next to a positive
//   count here is the sign of a process that was granted access while it ran.
// - `strips` is nil for `--diagnose`: that process has no panels, so panel facts stay unknown.

import AppKit
import ApplicationServices
import MenubarWindowsCore

enum DiagnosticsCollector {
    /// One strip panel of the running app.
    struct StripState {
        let screen: NSScreen
        let panelVisible: Bool
        let panelLevelOK: Bool
    }

    static func collect(strips: [StripState]?, launchedTrusted: Bool, hiddenFor: Int?) -> DiagnosticsSnapshot {
        let settings = Settings.shared
        let trusted = DemoMode.isOn || AXIsProcessTrusted()
        let windows = DemoMode.isOn ? DemoMode.windows : (trusted ? WindowProvider.allWindows() : [])
        let fullScreenFrames = settings.hideInFullScreen ? MenuBarGeometry.frontmostFullScreenFrames() : []
        let pickerShowsNotchLabels = MenuBarGeometry.anyScreenHasNotch

        func region(_ screen: NSScreen, fullScreenFrames: [CGRect?]) -> Bool {
            MenuBarGeometry.freeStrip(
                on: screen,
                width: CGFloat(settings.stripWidth),
                alignment: settings.alignment,
                pickerShowsNotchLabels: pickerShowsNotchLabels,
                coverAppleMenu: settings.coverAppleMenu,
                fullScreenFrames: fullScreenFrames
            ) != nil
        }

        let displays = NSScreen.screens.enumerated().map { index, screen -> DisplayFacts in
            let fits = region(screen, fullScreenFrames: [])
            let strip = strips?.first { $0.screen == screen }
            let onScreen = DemoMode.isOn
                ? (index == 0 ? windows : [])
                : WindowProvider.windows(on: screen, in: windows)
            return DisplayFacts(
                index: index,
                enabledInSettings: settings.isDisplayEnabled(Displays.uuid(of: screen)),
                menuBarReserved: MenuBarGeometry.reservedMenuBarHeight(screen) > 0,
                hasNotch: screen.auxiliaryTopLeftArea != nil,
                regionFits: fits,
                fullScreenHides: fits && !fullScreenFrames.isEmpty && !region(screen, fullScreenFrames: fullScreenFrames),
                windowCount: onScreen.count,
                panelVisible: strip?.panelVisible,
                panelLevelOK: strip?.panelLevelOK
            )
        }

        let info = ProcessInfo.processInfo.operatingSystemVersion
        return DiagnosticsSnapshot(
            accessibilityGranted: trusted,
            grantedAfterLaunch: trusted && !launchedTrusted && !DemoMode.isOn,
            axWindowCount: windows.count,
            systemWindowCount: systemWindowCount(),
            displays: displays,
            hideWhenSingleWindow: settings.hideWhenSingleWindow,
            hiddenForSeconds: hiddenFor,
            appVersion: AppInfo.version,
            buildNumber: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev",
            osVersion: "\(info.majorVersion).\(info.minorVersion)",
            architecture: architecture
        )
    }

    private static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    /// Ordinary on-screen windows of other apps, as the system reports them.
    private static func systemWindowCount() -> Int {
        if DemoMode.isOn { return DemoMode.windows.count }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return 0 }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return list.filter { entry in
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  (entry[kCGWindowOwnerPID as String] as? Int32) != ownPID,
                  let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Width"] ?? 0) >= 100 && (bounds["Height"] ?? 0) >= 100
        }.count
    }
}
