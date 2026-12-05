// ProblemReport.swift
// Builds the "Report a problem" message and sends it to the owner's supportdesk intake. Pure Foundation,
// so the exact bytes that leave the Mac are tested.
//
// Gotchas:
// - The wire schema is strict: subject 3 to 120 characters, body 10 to 4000 (padded when shorter), optional
//   email, severity always "low", optional context up to 1000 characters from the diagnostics summary, and
//   NO other fields. The server rejects unknown fields. The sender never adds any.
// - The JSON shown in the window is the same data that is posted (`ReportPayload.jsonData`), so what you
//   read is what is sent.
// - The endpoint must be https. The key goes in the `x-supportdesk-key` header only. Neither is ever put
//   in an outcome, an error text or a log line.
// - Only the diagnostics SUMMARY goes in `context`, never the full report. It has no window titles or app
//   names (Diagnostics.summary).
// - There is no network call except `ReportSender.send`, which the user triggers with the Send button.

import Foundation

public struct ReportPayload: Codable, Equatable, Sendable {
    public let subject: String
    public let body: String
    public let email: String?
    public let severity: String
    public let context: String?

    /// The pretty-printed JSON, with sorted keys and no escaped slashes. Posted as is.
    public var jsonData: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data()
    }

    public var jsonText: String { String(decoding: jsonData, as: UTF8.self) }

    /// The report as plain text for Copy report and a GitHub issue. Never includes the email: an issue is public.
    public var plainText: String {
        context.map { "\(body)\n\n--\nSent from: \($0)" } ?? body
    }
}

public enum ReportProblem: Error, Equatable, Sendable {
    case emptyText
    case invalidEmail
}

public enum ReportBuilder {
    public static let subjectRange = 3...120
    public static let bodyMaximum = 4000
    public static let bodyMinimum = 10
    public static let contextMaximum = 1000
    static let fallbackSubject = "Problem report"
    static let padding = "(No more details were given.)"

    /// - Parameters:
    ///   - text: what the user typed ("What is not working?").
    ///   - email: optional, so the owner can reply. Blank means none.
    ///   - diagnosticsSummary: the one-line summary, or nil when the user turned Include diagnostics off.
    public static func build(text: String, email: String, diagnosticsSummary: String?) -> Result<ReportPayload, ReportProblem> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyText) }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.isEmpty, !isPlausibleEmail(address) { return .failure(.invalidEmail) }

        var body = String(trimmed.prefix(bodyMaximum))
        if body.count < bodyMinimum { body += "\n\n" + padding }
        let context = diagnosticsSummary.map { String($0.prefix(contextMaximum)) }.flatMap { $0.isEmpty ? nil : $0 }
        return .success(ReportPayload(
            subject: subject(from: trimmed), body: body, email: address.isEmpty ? nil : address,
            severity: "low", context: context
        ))
    }

    /// The first line, whitespace squeezed, cut to 120 characters with "..." when longer.
    static func subject(from text: String) -> String {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let squeezed = firstLine.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
        if squeezed.count < subjectRange.lowerBound { return fallbackSubject }
        if squeezed.count <= subjectRange.upperBound { return squeezed }
        return String(squeezed.prefix(subjectRange.upperBound - 3)) + "..."
    }

    /// A prefilled "new issue" address. The body is cut so the address stays short, and it has no email.
    public static func issueURL(for payload: ReportPayload, repository: String) -> URL? {
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: payload.subject),
            URLQueryItem(name: "body", value: String(payload.plainText.prefix(1500)))
        ]
        return components?.url
    }

    /// A light check, not a full address parser: one @, text on both sides, a dot in the domain, no spaces.
    static func isPlausibleEmail(_ text: String) -> Bool {
        guard text.count <= 200, !text.contains(where: \.isWhitespace) else { return false }
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, let domain = parts.last else { return false }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        return labels.count >= 2 && labels.allSatisfy { !$0.isEmpty }
    }
}

public enum ReportOutcome: Equatable, Sendable {
    case sent(id: String)
    /// The server refused the content (HTTP 400). The text is the server's reason.
    case rejected(String)
    case rateLimited
    /// HTTP 401: the build's key is not accepted.
    case unauthorized
    /// No answer, a bad answer or another status.
    case failed
}

public struct ReportSender: Sendable {
    public static let keyHeader = "x-supportdesk-key"
    private let endpoint: URL
    private let key: String
    private let session: URLSession

    /// Nil unless the endpoint is https and the key is not blank.
    public init?(endpoint: String, key: String, session: URLSession = URLSession(configuration: .ephemeral)) {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host != nil, !trimmedKey.isEmpty else { return nil }
        self.endpoint = url
        self.key = trimmedKey
        self.session = session
    }

    public func send(_ payload: ReportPayload) async -> ReportOutcome {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: Self.keyHeader)
        request.httpBody = payload.jsonData
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failed }
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            switch http.statusCode {
            case 201: return .sent(id: object?["id"] as? String ?? "")
            case 400: return .rejected(object?["error"] as? String ?? "The report was not accepted.")
            case 401: return .unauthorized
            case 429: return .rateLimited
            default: return .failed
            }
        } catch {
            return .failed
        }
    }
}
