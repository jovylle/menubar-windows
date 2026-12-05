// Diagnostics.swift
// Turns a DiagnosticsSnapshot into plain-language findings (most urgent first) and a one-line summary.
//
// Gotchas:
// - A healthy snapshot gives exactly one .ok finding, so the list is never empty.
// - Without Accessibility, or with a granted-but-empty process, window counts mean nothing, so the
//   per-display "no windows" and "only one window" findings are skipped. Display settings findings stay.
// - Per display, only the first cause is reported (turned off, then menu bar hidden, then no room, then
//   full screen, then no windows, then single window, then panel). Later causes cannot show until the
//   earlier one is fixed.
// - The summary never contains window titles, app names or display names. DiagnosticsTests checks it.
// - Text is English, short, and meant to be read without a manual.

public enum DiagnosticsSeverity: Int, Equatable, Sendable, Comparable {
    case ok = 0
    case warning = 1
    case problem = 2

    public static func < (lhs: DiagnosticsSeverity, rhs: DiagnosticsSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct DiagnosticsFinding: Equatable, Sendable {
    public let severity: DiagnosticsSeverity
    public let headline: String
    public let advice: String

    public init(severity: DiagnosticsSeverity, headline: String, advice: String) {
        self.severity = severity
        self.headline = headline
        self.advice = advice
    }
}

public enum Diagnostics {
    public static func findings(for snapshot: DiagnosticsSnapshot) -> [DiagnosticsFinding] {
        var findings: [DiagnosticsFinding] = []
        var windowDataTrusted = true

        if !snapshot.accessibilityGranted {
            windowDataTrusted = false
            findings.append(DiagnosticsFinding(
                severity: .problem,
                headline: "Accessibility is not granted.",
                advice: "Without it the strip cannot list windows. Open System Settings > Privacy & Security > "
                    + "Accessibility and turn MenubarWindows on. After an update, remove it and add it again."
            ))
        } else if snapshot.grantedAfterLaunch {
            windowDataTrusted = false
            findings.append(DiagnosticsFinding(
                severity: .problem,
                headline: "Accessibility was granted while the app was running.",
                advice: "A process that gains access this way can read incomplete window lists. Quit and open "
                    + "MenubarWindows again."
            ))
        } else if snapshot.axWindowCount == 0, snapshot.systemWindowCount > 0 {
            windowDataTrusted = false
            findings.append(DiagnosticsFinding(
                severity: .problem,
                headline: "Accessibility is on, but the app gets no windows.",
                advice: "macOS shows \(snapshot.systemWindowCount) windows on screen and the app can read none. "
                    + "Quit and open MenubarWindows again. If it stays empty, remove it from Accessibility and add it again."
            ))
        }

        if let seconds = snapshot.hiddenForSeconds, seconds > 0 {
            findings.append(DiagnosticsFinding(
                severity: .warning,
                headline: "The strips are hidden for \(seconds) more seconds.",
                advice: "You chose Hide for a while from a tab's menu. They come back by themselves."
            ))
        }

        for display in snapshot.displays {
            if let finding = finding(for: display, snapshot: snapshot, windowDataTrusted: windowDataTrusted) {
                findings.append(finding)
            }
        }

        if findings.isEmpty {
            findings.append(DiagnosticsFinding(
                severity: .ok,
                headline: "No problems found.",
                advice: "Accessibility is granted and every enabled display can show its strip."
            ))
        }
        return findings.sorted { $0.severity > $1.severity }
    }

    private static func finding(for display: DisplayFacts, snapshot: DiagnosticsSnapshot, windowDataTrusted: Bool) -> DiagnosticsFinding? {
        let name = "display \(display.index + 1)"
        if !display.enabledInSettings {
            return DiagnosticsFinding(
                severity: .warning, headline: "No strip on \(name): it is turned off in Settings.",
                advice: "Turn it on in Settings > Displays."
            )
        }
        if !display.menuBarReserved {
            return DiagnosticsFinding(
                severity: .warning, headline: "No strip on \(name): its menu bar is hidden.",
                advice: "The strip needs a menu bar that stays visible. In System Settings > Control Center, "
                    + "set Automatically hide and show the menu bar to Never."
            )
        }
        if !display.regionFits {
            let room = display.hasNotch ? "beside the notch" : "in the menu bar"
            return DiagnosticsFinding(
                severity: .warning, headline: "No strip on \(name): there is not enough room \(room).",
                advice: "Menu titles or status icons take the space. Turn on Cover the Apple menu, make the strip "
                    + "narrower in Settings > Appearance, or close some menu bar apps."
            )
        }
        if display.fullScreenHides {
            return DiagnosticsFinding(
                severity: .warning, headline: "No strip on \(name): a full-screen app is in front.",
                advice: "This is on purpose. Turn off Hide in full screen in Settings > Behaviour to keep the strip."
            )
        }
        if windowDataTrusted {
            if display.windowCount == 0 {
                return DiagnosticsFinding(
                    severity: .warning, headline: "No strip on \(name): it has no windows.",
                    advice: "The strip shows windows that sit on its display. Open a window there, or check that "
                        + "small helper windows are not being ignored (Settings > Behaviour)."
                )
            }
            if snapshot.hideWhenSingleWindow, display.windowCount <= 1 {
                return DiagnosticsFinding(
                    severity: .warning, headline: "No strip on \(name): it has only one window.",
                    advice: "Turn off Hide with a single window in Settings > Behaviour."
                )
            }
            if display.panelVisible == false {
                return DiagnosticsFinding(
                    severity: .problem, headline: "The strip on \(name) is not on screen, though it should be.",
                    advice: "Press Re-check. If it stays missing, quit and open MenubarWindows again."
                )
            }
            if display.panelLevelOK == false {
                return DiagnosticsFinding(
                    severity: .problem, headline: "The strip on \(name) sits below the menu bar.",
                    advice: "Its window level was changed. Quit and open MenubarWindows again."
                )
            }
        }
        return nil
    }

    public static func level(for findings: [DiagnosticsFinding]) -> DiagnosticsSeverity {
        findings.map(\.severity).max() ?? .ok
    }

    public static func headline(for level: DiagnosticsSeverity) -> String {
        switch level {
        case .ok: return "Everything needed is working."
        case .warning: return "The strip is hidden or limited for a reason below."
        case .problem: return "Something is stopping the strip from working."
        }
    }

    /// One line for bug reports. No window titles, app names or display names.
    public static func summary(for snapshot: DiagnosticsSnapshot) -> String {
        var parts = [
            "MenubarWindows \(snapshot.appVersion) (\(snapshot.buildNumber))",
            "macOS \(snapshot.osVersion) \(snapshot.architecture)",
            "accessibility \(snapshot.accessibilityGranted ? "granted" : "not granted")"
        ]
        if snapshot.grantedAfterLaunch { parts.append("granted after launch") }
        parts.append("windows read \(snapshot.axWindowCount) of \(snapshot.systemWindowCount) on screen")
        if let seconds = snapshot.hiddenForSeconds, seconds > 0 { parts.append("hidden for \(seconds)s") }
        for display in snapshot.displays {
            var state: [String] = []
            state.append(display.enabledInSettings ? "on" : "off")
            if display.hasNotch { state.append("notch") }
            if !display.menuBarReserved { state.append("menu bar hidden") }
            if !display.regionFits { state.append("no room") }
            if display.fullScreenHides { state.append("full screen") }
            state.append(display.windowCount == 1 ? "1 window" : "\(display.windowCount) windows")
            if let visible = display.panelVisible { state.append(visible ? "strip shown" : "strip not shown") }
            if display.panelLevelOK == false { state.append("level wrong") }
            parts.append("display \(display.index + 1): \(state.joined(separator: ", "))")
        }
        return parts.joined(separator: "; ")
    }

    /// The full text the Copy button and `--diagnose` print: the summary, then each finding.
    public static func report(for snapshot: DiagnosticsSnapshot) -> String {
        let findings = findings(for: snapshot)
        var lines = [summary(for: snapshot), ""]
        for finding in findings {
            let tag: String
            switch finding.severity {
            case .ok: tag = "OK"
            case .warning: tag = "NOTE"
            case .problem: tag = "PROBLEM"
            }
            lines.append("[\(tag)] \(finding.headline)")
            lines.append("       \(finding.advice)")
        }
        return lines.joined(separator: "\n")
    }
}
