// TabParts.swift
// Which pieces a tab shows: the app icon, the app name, the window title. The name and the title are the
// same choice as the label mode (App name, Window title, App name and title, Icon only), seen as two
// switches. Pure, so Settings, the strip and the preview agree and the rules are tested.
//
// Gotchas:
// - A tab is never empty. When the icon switch is off and the label has no text, the icon stays on
//   (`iconIsForced`), and Settings says so in its help text.
// - The two text switches are stored as the label mode, so presets and old settings keep working. Both off
//   is `.iconOnly`.
// - The "+N" overflow tab and the permission tab are not window tabs; they always show their text.

import Foundation

public struct TabParts: Equatable, Sendable {
    public let showsAppName: Bool
    public let showsTitle: Bool
    /// The icon is drawn: switched on, or forced because the tab would otherwise be empty.
    public let showsIcon: Bool
    /// The icon switch is off but the icon is drawn anyway, because no text is shown.
    public let iconIsForced: Bool

    public init(iconSwitch: Bool, label: TabLabelMode) {
        let name = label == .appName || label == .appAndTitle
        let title = label == .windowTitle || label == .appAndTitle
        showsAppName = name
        showsTitle = title
        iconIsForced = !iconSwitch && !name && !title
        showsIcon = iconSwitch || iconIsForced
    }

    /// The label mode for two text switches.
    public static func label(appName: Bool, title: Bool) -> TabLabelMode {
        switch (appName, title) {
        case (true, true): return .appAndTitle
        case (true, false): return .appName
        case (false, true): return .windowTitle
        case (false, false): return .iconOnly
        }
    }
}
