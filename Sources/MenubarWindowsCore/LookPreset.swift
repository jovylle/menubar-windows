// LookPreset.swift
// The look presets: six named bundles of the appearance settings (theme, tab style, active indicator,
// accent, tab height, equal width, label mode). Pure data, no AppKit. The Settings screen applies a bundle
// by assigning those seven fields and nothing else, so order, displays, hide rules and pinning are untouched.
//
// Gotchas:
// - Raw values are stored in UserDefaults ("mw.lookPreset"). Never rename them. A missing or unknown value
//   reads as Classic, and `isCustomized` is computed from the live settings, so nobody is migrated.
// - Classic is today's default look, field for field. LookPresetTests pins every value, and the demo render
//   was compared before and after this file existed.
// - Text and fill colors come from TabPalette, keyed only by theme and indicator, so every preset inherits
//   its 4.5:1 text contrast. LookPresetTests checks it per preset anyway, in light and dark.
// - An accent is an sRGB RGBA array (like the stored custom accent). `light` is the variant used in light
//   mode: the dark-mode value is too pale on a light tab. Nil means one color for both.
// - Accent colors are held to 2.5:1 over the active tab's fill, a floor for the 2 pt underline. Text is
//   held to 4.5:1.

import Foundation

public enum LookAccent: Equatable, Sendable {
    /// The macOS accent color the user set in System Settings.
    case system
    /// A fixed color. `dark` is used in dark mode (and when `light` is nil), `light` in light mode.
    case custom(dark: [Double], light: [Double]?)

    /// An opaque sRGB color from a 0xRRGGBB value.
    public static func rgba(hex: UInt32) -> [Double] {
        [
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255,
            1
        ]
    }
}

/// The appearance fields a look bundles, and nothing else.
public struct LookValues: Equatable, Sendable {
    public var theme: ColorTheme
    public var style: TabStyle
    public var indicator: ActiveIndicator
    public var accent: LookAccent
    /// Percent of the menu bar height.
    public var tabHeightPercent: Double
    public var equalTabWidth: Bool
    public var label: TabLabelMode

    public init(
        theme: ColorTheme, style: TabStyle, indicator: ActiveIndicator, accent: LookAccent,
        tabHeightPercent: Double, equalTabWidth: Bool, label: TabLabelMode
    ) {
        self.theme = theme
        self.style = style
        self.indicator = indicator
        self.accent = accent
        self.tabHeightPercent = tabHeightPercent
        self.equalTabWidth = equalTabWidth
        self.label = label
    }
}

public enum LookPreset: String, CaseIterable, Identifiable, Sendable {
    case classic
    case blackNotch
    case rounded
    case compact
    case amber
    case mono

    public var id: String { rawValue }

    /// The look of a fresh install, and the fallback for a missing or unknown stored value.
    public static let defaultPreset: LookPreset = .classic

    public var title: String {
        switch self {
        case .classic: return "Classic"
        case .blackNotch: return "Black Notch"
        case .rounded: return "Rounded"
        case .compact: return "Compact"
        case .amber: return "Amber"
        case .mono: return "Mono"
        }
    }

    public var tagline: String {
        switch self {
        case .classic: return "The original, follows the system"
        case .blackNotch: return "Pure black, flush with the top"
        case .rounded: return "Soft tabs with a brighter fill"
        case .compact: return "Shorter tabs, app names only"
        case .amber: return "Warm amber underline"
        case .mono: return "Grayscale, high contrast"
        }
    }

    public var values: LookValues {
        switch self {
        case .classic:
            return LookValues(
                theme: .system, style: .square, indicator: .brighterFill, accent: .system,
                tabHeightPercent: 85, equalTabWidth: true, label: .appAndTitle
            )
        case .blackNotch:
            return LookValues(
                theme: .black, style: .square, indicator: .underline, accent: .system,
                tabHeightPercent: 100, equalTabWidth: true, label: .appAndTitle
            )
        case .rounded:
            return LookValues(
                theme: .system, style: .rounded, indicator: .brighterFill, accent: .system,
                tabHeightPercent: 85, equalTabWidth: true, label: .appAndTitle
            )
        case .compact:
            return LookValues(
                theme: .system, style: .square, indicator: .brighterFill, accent: .system,
                tabHeightPercent: 70, equalTabWidth: false, label: .appName
            )
        case .amber:
            return LookValues(
                theme: .system, style: .square, indicator: .underline,
                accent: .custom(dark: LookAccent.rgba(hex: 0xF2A33A), light: LookAccent.rgba(hex: 0xC77A12)),
                tabHeightPercent: 85, equalTabWidth: true, label: .appAndTitle
            )
        case .mono:
            return LookValues(
                theme: .system, style: .square, indicator: .underline,
                accent: .custom(dark: LookAccent.rgba(hex: 0xF5F5F5), light: LookAccent.rgba(hex: 0x111111)),
                tabHeightPercent: 85, equalTabWidth: true, label: .appAndTitle
            )
        }
    }
}
