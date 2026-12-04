// TabPartsTests.swift
// Swift Testing. The icon, app name and window title switches, and the rule that a tab is never empty.

import Testing
@testable import MenubarWindowsCore

@Suite("Tab parts")
struct TabPartsTests {
    @Test("every label mode maps to its two text switches and back")
    func roundTrip() {
        for mode in TabLabelMode.allCases {
            let parts = TabParts(iconSwitch: true, label: mode)
            #expect(TabParts.label(appName: parts.showsAppName, title: parts.showsTitle) == mode)
        }
    }

    @Test("the default shows the icon, the app name and the title")
    func defaults() {
        let parts = TabParts(iconSwitch: true, label: .appAndTitle)
        #expect(parts.showsIcon && parts.showsAppName && parts.showsTitle && !parts.iconIsForced)
    }

    @Test("with the icon off and some text on, the icon is hidden")
    func iconOff() {
        for mode in [TabLabelMode.appName, .windowTitle, .appAndTitle] {
            let parts = TabParts(iconSwitch: false, label: mode)
            #expect(!parts.showsIcon && !parts.iconIsForced)
        }
    }

    @Test("with the icon off and no text, the icon is forced on so the tab is never empty")
    func neverEmpty() {
        let parts = TabParts(iconSwitch: false, label: .iconOnly)
        #expect(parts.showsIcon && parts.iconIsForced)
        #expect(!parts.showsAppName && !parts.showsTitle)
    }

    @Test("icon only with the icon switch on is not forced")
    func iconOnlyNotForced() {
        let parts = TabParts(iconSwitch: true, label: .iconOnly)
        #expect(parts.showsIcon && !parts.iconIsForced)
    }
}
