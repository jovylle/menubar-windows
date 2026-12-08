// ReportWindow.swift
// "Report a problem": one required note, an optional email, an Include diagnostics checkbox and a
// "Show what is sent" disclosure that prints the exact JSON. Send posts it to the owner's supportdesk.
// Without an endpoint in this build, the window offers Copy report and Open a GitHub issue instead.
//
// Gotchas:
// - Endpoint and key come ONLY from Info.plist keys MWSupportURL and MWSupportKey, which scripts/build-app.sh
//   writes from the build-time variables MW_SUPPORT_URL and MW_SUPPORT_KEY when both are set. They are
//   never in the repo, and this file never prints or logs them. A build without them has no Send button.
// - Nothing is sent until the user presses Send. The GitHub button opens the browser only on click, and its
//   address has no email.
// - Demo mode never sends. `-mw.demoSupport YES` shows the window as if the build had an endpoint, so the
//   Send state can be captured; pressing Send there only says nothing was sent.
// - The text the user types is not stored anywhere. Closing the window drops it.

import AppKit
import MenubarWindowsCore
import SwiftUI

enum SupportConfig {
    /// A sender when this build was made with both MW_SUPPORT_URL and MW_SUPPORT_KEY.
    static var sender: ReportSender? {
        guard !DemoMode.isOn,
              let url = Bundle.main.object(forInfoDictionaryKey: "MWSupportURL") as? String,
              let key = Bundle.main.object(forInfoDictionaryKey: "MWSupportKey") as? String else { return nil }
        return ReportSender(endpoint: url, key: key)
    }

    static var offersSend: Bool { sender != nil || (DemoMode.isOn && DemoMode.showsSupportSend) }
    static let repository = "jovylle/menubar-windows"
}

final class ReportModel: ObservableObject {
    @Published var text = ""
    @Published var email = ""
    @Published var includeDiagnostics = true
    @Published var message: String?
    @Published var sending = false
    private let summary: () -> String

    init(summary: @escaping () -> String) {
        self.summary = summary
        text = DemoMode.reportText ?? ""
    }

    var result: Result<ReportPayload, ReportProblem> {
        ReportBuilder.build(text: text, email: email, diagnosticsSummary: includeDiagnostics ? summary() : nil)
    }

    var json: String {
        switch result {
        case .success(let payload): return payload.jsonText
        case .failure(.emptyText): return "Type what is not working and the report appears here."
        case .failure(.invalidEmail): return "The email address does not look right, so nothing can be sent yet."
        }
    }

    var canSubmit: Bool { if case .success = result { return !sending } else { return false } }

    func copy() {
        guard case .success(let payload) = result else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload.plainText, forType: .string)
        message = "Copied. Paste it into an email or an issue."
    }

    func openIssue() {
        guard case .success(let payload) = result,
              let url = ReportBuilder.issueURL(for: payload, repository: SupportConfig.repository) else { return }
        NSWorkspace.shared.open(url)
    }

    @MainActor
    func send() async {
        guard case .success(let payload) = result else { return }
        if DemoMode.isOn {
            message = "Demo mode: nothing was sent."
            return
        }
        guard let sender = SupportConfig.sender else { return }
        sending = true
        message = "Sending…"
        let outcome = await sender.send(payload)
        sending = false
        switch outcome {
        case .sent:
            message = "Sent. Thank you."
            text = ""
        case .rejected(let reason): message = "The report was not accepted: \(reason)"
        case .rateLimited: message = "Too many reports from this Mac. Try again later, or copy the report."
        case .unauthorized: message = "This build's report key was not accepted. Copy the report or open a GitHub issue."
        case .failed: message = "Could not reach the report server. Check your connection, or copy the report."
        }
    }
}

struct ReportView: View {
    @ObservedObject var model: ReportModel
    @State private var showsJSON = DemoMode.reportText != nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Report a problem").font(.title3.bold())
            Text("What is not working? A few words is enough")
                .font(.callout)
            TextField("For example: the strip is empty on my second display", text: $model.text, axis: .vertical)
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("What is not working?")
            TextField("Email (optional, so I can reply)", text: $model.email)
                .textFieldStyle(.roundedBorder)
            Toggle("Include diagnostics", isOn: $model.includeDiagnostics)
            Text("Diagnostics are one line: versions, whether Accessibility is on, and how many windows and displays. "
                + "No window titles or app names.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("Show what is sent", isExpanded: $showsJSON) {
                ScrollView {
                    Text(model.json)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 120)
            }
            if !SupportConfig.offersSend {
                Text("This build has no report address, so nothing can be sent from here. Copy the report, or open a "
                    + "GitHub issue (it opens your browser when you click).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message {
                Text(message).font(.callout)
            }
            Spacer(minLength: 0)
            HStack {
                Button("Copy report") { model.copy() }.disabled(!model.canSubmit)
                if SupportConfig.offersSend {
                    Spacer()
                    Button("Send") { Task { await model.send() } }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!model.canSubmit)
                } else {
                    Button("Open a GitHub issue") { model.openIssue() }.disabled(!model.canSubmit)
                    Spacer()
                }
            }
        }
        .padding(20)
        .frame(width: 520, height: 470)
    }

    private var message: String? { model.message }
}

final class ReportWindowController: HostedWindowController {
    static let shared = ReportWindowController()
    /// Set by the app delegate: the diagnostics summary of the running app.
    static var summary: () -> String = {
        Diagnostics.summary(for: DiagnosticsWindowController.provider())
    }

    private init() {
        super.init(title: "Report a problem") {
            AnyView(ReportView(model: ReportModel(summary: ReportWindowController.summary)))
        }
    }
}
