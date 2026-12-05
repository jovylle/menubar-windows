// DiagnoseCommand.swift
// `--diagnose`: prints the same plain-language findings as the Diagnostics window, then exits. It runs in
// its own process, so panel facts are unknown and "granted after launch" cannot be told; it still shows
// Accessibility, windows read versus windows on screen, and every display's state.
//
// Gotcha: the output has no window titles or app names, so it is safe to paste into a bug report.

import Foundation
import MenubarWindowsCore

enum DiagnoseCommand {
    static func run() {
        let snapshot = DiagnosticsCollector.collect(strips: nil, launchedTrusted: true, hiddenFor: nil)
        print(Diagnostics.report(for: snapshot))
    }
}
