// Appearance.swift
// The three appearance choices a look preset bundles: color theme, tab style and active-tab indicator. They
// live in Core (not next to the Settings screen) so LookPreset can name them and be tested. The user-facing
// titles stay in the app target, in Settings.swift.
//
// Gotchas:
// - Raw values are stored in UserDefaults ("mw.colorTheme", "mw.style", "mw.indicator"). Never rename them.

import Foundation

public enum TabStyle: String, CaseIterable, Identifiable, Sendable {
    case square
    case rounded
    public var id: String { rawValue }
}

public enum ColorTheme: String, CaseIterable, Identifiable, Sendable {
    case system
    case black
    public var id: String { rawValue }
}

public enum ActiveIndicator: String, CaseIterable, Identifiable, Sendable {
    case underline
    case brighterFill
    case both
    public var id: String { rawValue }
    public var showsUnderline: Bool { self != .brighterFill }
    public var showsFill: Bool { self != .underline }
}
