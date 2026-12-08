// DiagnosticsTests.swift
// Swift Testing. Each cause of an empty or hidden strip gets its own plain-language finding, the healthy
// case gives one OK finding, and the summary line stays free of titles and names.

import Testing
@testable import MenubarWindowsCore

@Suite("Diagnostics")
struct DiagnosticsTests {
    private func snapshot(
        granted: Bool = true, afterLaunch: Bool = false, ax: Int = 3, system: Int = 3,
        single: Bool = false, hiddenFor: Int? = nil, _ displays: [DisplayFacts] = [DisplayFacts(index: 0, windowCount: 3)]
    ) -> DiagnosticsSnapshot {
        DiagnosticsSnapshot(
            accessibilityGranted: granted, grantedAfterLaunch: afterLaunch, axWindowCount: ax,
            systemWindowCount: system, displays: displays, hideWhenSingleWindow: single,
            hiddenForSeconds: hiddenFor, appVersion: "0.2.0", buildNumber: "18", osVersion: "15.1"
        )
    }

    private func headlines(_ snapshot: DiagnosticsSnapshot) -> [String] {
        Diagnostics.findings(for: snapshot).map(\.headline)
    }

    @Test("a healthy snapshot gives one OK finding")
    func healthy() {
        let findings = Diagnostics.findings(for: snapshot())
        #expect(findings.count == 1)
        #expect(findings[0].severity == .ok)
        #expect(Diagnostics.level(for: findings) == .ok)
    }

    @Test("Accessibility not granted is a problem and comes first")
    func notGranted() {
        let findings = Diagnostics.findings(for: snapshot(granted: false, ax: 0, [DisplayFacts(index: 0, enabledInSettings: false)]))
        #expect(findings[0].severity == .problem)
        #expect(findings[0].headline.contains("not granted"))
        #expect(findings.count == 2)
    }

    @Test("granted after launch asks for a restart")
    func grantedAfterLaunch() {
        let findings = Diagnostics.findings(for: snapshot(afterLaunch: true))
        #expect(findings.count == 1)
        #expect(findings[0].severity == .problem)
        #expect(findings[0].advice.contains("Quit and open"))
    }

    @Test("granted but reading nothing while the system shows windows asks for a restart")
    func incompleteData() {
        let findings = Diagnostics.findings(for: snapshot(ax: 0, system: 5, [DisplayFacts(index: 0, windowCount: 0)]))
        #expect(findings.count == 1)
        #expect(findings[0].headline.contains("gets no windows"))
    }

    @Test("an empty desktop is not mistaken for incomplete data")
    func emptyDesktop() {
        let findings = Diagnostics.findings(for: snapshot(ax: 0, system: 0, [DisplayFacts(index: 0, windowCount: 0)]))
        #expect(findings.count == 1)
        #expect(findings[0].headline.contains("no windows"))
    }

    @Test("each display cause has its own finding")
    func displayCauses() {
        let cases: [(DisplayFacts, String)] = [
            (DisplayFacts(index: 1, enabledInSettings: false), "turned off in Settings"),
            (DisplayFacts(index: 0, menuBarReserved: false), "menu bar is hidden"),
            (DisplayFacts(index: 0, hasNotch: true, regionFits: false), "beside the notch"),
            (DisplayFacts(index: 0, regionFits: false), "in the menu bar"),
            (DisplayFacts(index: 0, fullScreenHides: true, windowCount: 2), "full-screen"),
            (DisplayFacts(index: 0, windowCount: 0), "no windows"),
            (DisplayFacts(index: 0, windowCount: 3, panelVisible: false), "not on screen"),
            (DisplayFacts(index: 0, windowCount: 3, panelVisible: true, panelLevelOK: false), "below the menu bar")
        ]
        for (display, text) in cases {
            let found = headlines(snapshot([display]))
            #expect(found.count == 1 && found[0].contains(text), "\(text): \(found)")
        }
    }

    @Test("one window is a finding only when the single-window rule is on")
    func singleWindow() {
        let display = DisplayFacts(index: 0, windowCount: 1)
        #expect(headlines(snapshot(single: true, [display]))[0].contains("only one window"))
        #expect(Diagnostics.findings(for: snapshot(single: false, [display]))[0].severity == .ok)
    }

    @Test("a hide timer is reported")
    func hideTimer() {
        #expect(headlines(snapshot(hiddenFor: 20)).contains { $0.contains("hidden for 20 more seconds") })
    }

    @Test("findings are ordered with problems first")
    func ordering() {
        let findings = Diagnostics.findings(for: snapshot(afterLaunch: true, [DisplayFacts(index: 0, enabledInSettings: false)]))
        #expect(findings.map(\.severity) == [.problem, .warning])
        #expect(Diagnostics.level(for: findings) == .problem)
    }

    @Test("the summary is one line with counts and versions and nothing else")
    func summaryLine() {
        let line = Diagnostics.summary(for: snapshot(hiddenFor: 5, [DisplayFacts(index: 0, hasNotch: true, windowCount: 3, panelVisible: true)]))
        #expect(!line.contains("\n"))
        #expect(line.contains("MenubarWindows 0.2.0 (18)"))
        #expect(line.contains("display 1: on, notch, 3 windows, strip shown"))
        #expect(line.contains("windows read 3 of 3 on screen"))
        let one = Diagnostics.summary(for: snapshot([DisplayFacts(index: 0, windowCount: 1)]))
        #expect(one.contains("1 window") && !one.contains("1 windows"))
    }

    @Test("the summary and the report never carry window titles or app names")
    func noTitles() {
        // The snapshot has no field for a title, an app name or a display name. Check the text is built
        // only from the fixed words, numbers and the version strings, for a busy multi-display case.
        let displays = [
            DisplayFacts(index: 0, hasNotch: true, windowCount: 7, panelVisible: true, panelLevelOK: true),
            DisplayFacts(index: 1, enabledInSettings: false, windowCount: 2)
        ]
        let shot = snapshot(afterLaunch: true, hiddenFor: 9, displays)
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,:;()-[]>\n")
        let summary = Diagnostics.summary(for: shot)
        #expect(summary.allSatisfy { allowed.contains($0) })
        #expect(!summary.contains("\""))
        // The report is the summary plus fixed advice text.
        #expect(Diagnostics.report(for: shot).hasPrefix(summary))
        #expect(!Diagnostics.summary(for: shot).contains("\n"))
    }
}
