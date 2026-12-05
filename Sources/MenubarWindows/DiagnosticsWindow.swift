// DiagnosticsWindow.swift
// The Diagnostics window: why the strip may be empty or hidden, in plain words, with advice, plus
// Re-check, Open Accessibility settings and Copy diagnostics. Opened from the app menu, the strip's
// right-click menu and `-mw.openDiagnostics YES`.
//
// Gotchas:
// - The snapshot comes from `DiagnosticsWindowController.provider`, which the app delegate sets. It runs on
//   the main thread each time Re-check is pressed, and once when the window opens.
// - "Open Accessibility settings" only opens the pane. It does not trigger the system prompt.
// - Copy puts the same text `--diagnose` prints on the pasteboard. It has no window titles or app names.
// - Meaning is never color alone: every finding starts with a word (Problem, Note, OK) and an icon.

import AppKit
import MenubarWindowsCore
import SwiftUI

final class DiagnosticsModel: ObservableObject {
    @Published private(set) var snapshot: DiagnosticsSnapshot
    private let provider: () -> DiagnosticsSnapshot

    init(provider: @escaping () -> DiagnosticsSnapshot) {
        self.provider = provider
        snapshot = provider()
    }

    var findings: [DiagnosticsFinding] { Diagnostics.findings(for: snapshot) }
    var report: String { Diagnostics.report(for: snapshot) }

    func recheck() { snapshot = provider() }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }
}

struct DiagnosticsView: View {
    @ObservedObject var model: DiagnosticsModel
    @State private var copied = false

    var body: some View {
        let findings = model.findings
        let level = Diagnostics.level(for: findings)
        VStack(alignment: .leading, spacing: 12) {
            Text(Diagnostics.headline(for: level)).font(.title3.bold())
            Text(Diagnostics.summary(for: model.snapshot))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(findings.enumerated()), id: \.offset) { _, finding in
                        FindingRow(finding: finding)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Re-check") { model.recheck(); copied = false }
                Button("Open Accessibility settings") { AccessibilityAccess.openSettings() }
                Button("Report a problem…") { ReportWindowController.shared.show() }
                Spacer()
                Button(copied ? "Copied" : "Copy diagnostics") { model.copy(); copied = true }
            }
        }
        .padding(20)
        .frame(width: 560, height: 420)
    }
}

private struct FindingRow: View {
    let finding: DiagnosticsFinding

    private var label: (word: String, symbol: String, color: Color) {
        switch finding.severity {
        case .ok: return ("OK", "checkmark.circle.fill", .green)
        case .warning: return ("Note", "info.circle.fill", .orange)
        case .problem: return ("Problem", "exclamationmark.triangle.fill", .red)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: label.symbol).foregroundStyle(label.color).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(label.word): \(finding.headline)").font(.headline)
                Text(finding.advice)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

final class DiagnosticsWindowController: HostedWindowController {
    static let shared = DiagnosticsWindowController()
    /// Set by the app delegate: reads the running app's live state.
    static var provider: () -> DiagnosticsSnapshot = {
        DiagnosticsCollector.collect(strips: nil, launchedTrusted: AXIsProcessTrusted(), hiddenFor: nil)
    }

    private init() {
        super.init(title: "\(AppInfo.displayName) Diagnostics") {
            AnyView(DiagnosticsView(model: DiagnosticsModel(provider: DiagnosticsWindowController.provider)))
        }
    }
}
