// ProblemReportTests.swift
// Swift Testing. The report matches the supportdesk intake schema, the JSON shown is the JSON posted,
// and the sender maps every answer. A URLProtocol stub stands in for the network: no real request is made.

import Foundation
import Testing
@testable import MenubarWindowsCore

/// Answers every request itself. Tests that use it run serialized.
final class StubProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int, Data))?
    static var seen: [URLRequest] = []
    static var seenBodies: [Data] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
            stream.close()
        } else if let direct = request.httpBody {
            body = direct
        }
        Self.seen.append(request)
        Self.seenBodies.append(body)
        let (status, data) = Self.handler?(request) ?? (500, Data())
        if let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("Problem report builder")
struct ReportBuilderTests {
    private func payload(_ text: String, email: String = "", summary: String? = nil) throws -> ReportPayload {
        try ReportBuilder.build(text: text, email: email, diagnosticsSummary: summary).get()
    }

    @Test("a short note gets a subject, a padded body and severity low")
    func shortNote() throws {
        let report = try payload("Tabs gone")
        #expect(report.subject == "Tabs gone")
        #expect(report.body.count >= 10)
        #expect(report.body.hasPrefix("Tabs gone"))
        #expect(report.severity == "low")
        #expect(report.email == nil && report.context == nil)
    }

    @Test("every limit of the intake schema holds")
    func limits() throws {
        for text in ["a", "ab", "abc", String(repeating: "x", count: 5000), "line one\nline two", "   hi   "] {
            let report = try payload(text, summary: String(repeating: "s", count: 3000))
            #expect((3...120).contains(report.subject.count), "subject for \(text.prefix(5)): \(report.subject.count)")
            #expect((10...4000 + ReportBuilder.padding.count + 2).contains(report.body.count))
            #expect(report.body.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10)
            #expect(report.context?.count == 1000)
        }
        #expect(try payload(String(repeating: "y", count: 5000)).body.count == 4000)
    }

    @Test("the subject is the first line, squeezed, and cut with dots when long")
    func subjectRules() throws {
        #expect(try payload("The   strip\tis empty\nmore detail here").subject == "The strip is empty")
        let long = try payload(String(repeating: "word ", count: 60)).subject
        #expect(long.count == 120 && long.hasSuffix("..."))
        #expect(try payload("hi").subject == "Problem report")
    }

    @Test("a blank note is refused")
    func blank() {
        #expect(ReportBuilder.build(text: "  \n ", email: "", diagnosticsSummary: nil) == .failure(.emptyText))
    }

    @Test("email is optional, trimmed, and checked")
    func email() throws {
        #expect(try payload("something broke", email: " me@example.com ").email == "me@example.com")
        #expect(try payload("something broke", email: "  ").email == nil)
        for bad in ["nope", "a@b", "a b@c.com", "@x.com", "a@@b.com", "a@b..com"] {
            #expect(ReportBuilder.build(text: "something broke", email: bad, diagnosticsSummary: nil) == .failure(.invalidEmail), "\(bad)")
        }
    }

    @Test("the JSON has only the schema's fields and omits what is not given")
    func jsonFields() throws {
        let plain = try payload("something broke")
        let object = try #require(JSONSerialization.jsonObject(with: plain.jsonData) as? [String: Any])
        #expect(Set(object.keys) == ["subject", "body", "severity"])
        let full = try payload("something broke", email: "me@example.com", summary: "MenubarWindows 0.2.0")
        let all = try #require(JSONSerialization.jsonObject(with: full.jsonData) as? [String: Any])
        #expect(Set(all.keys) == ["subject", "body", "severity", "email", "context"])
        #expect(!full.jsonText.contains("\\/"))
    }

    @Test("plain text and the issue address never carry the email")
    func publicText() throws {
        let report = try payload("something broke badly", email: "me@example.com", summary: "MenubarWindows 0.2.0; macOS 15.1")
        #expect(report.plainText.contains("Sent from: MenubarWindows 0.2.0"))
        #expect(!report.plainText.contains("me@example.com"))
        let url = try #require(ReportBuilder.issueURL(for: report, repository: "jovylle/menubar-windows"))
        #expect(url.absoluteString.hasPrefix("https://github.com/jovylle/menubar-windows/issues/new?"))
        #expect(!url.absoluteString.contains("example.com"))
        let long = try payload(String(repeating: "z", count: 4000))
        #expect(try #require(ReportBuilder.issueURL(for: long, repository: "a/b")).absoluteString.count < 2000)
    }

    @Test("without diagnostics there is no context field")
    func noContext() throws {
        let report = try payload("something broke", summary: nil)
        #expect(!report.jsonText.contains("context"))
    }
}

@Suite("Report sender", .serialized)
struct ReportSenderTests {
    private func sender(_ endpoint: String = "https://support.test/api/intake", key: String = "secret-key-123") -> ReportSender? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return ReportSender(endpoint: endpoint, key: key, session: URLSession(configuration: configuration))
    }

    private let report = ReportPayload(subject: "Tabs gone", body: "The tabs are gone.", email: nil, severity: "low", context: nil)

    private func respond(_ status: Int, _ json: String) {
        StubProtocol.seen = []
        StubProtocol.seenBodies = []
        StubProtocol.handler = { _ in (status, Data(json.utf8)) }
    }

    @Test("only an https endpoint and a key make a sender")
    func configuration() {
        #expect(ReportSender(endpoint: "http://support.test/api", key: "k") == nil)
        #expect(ReportSender(endpoint: "not a url", key: "k") == nil)
        #expect(ReportSender(endpoint: "https://support.test/api", key: "  ") == nil)
        #expect(ReportSender(endpoint: "", key: "k") == nil)
        #expect(ReportSender(endpoint: "https://support.test/api", key: "k") != nil)
    }

    @Test("it posts the exact JSON with the key header and nothing else")
    func request() async throws {
        respond(201, #"{"id":"t-1012","message":"ok"}"#)
        let live = try #require(sender())
        let outcome = await live.send(report)
        #expect(outcome == .sent(id: "t-1012"))
        let request = try #require(StubProtocol.seen.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://support.test/api/intake")
        #expect(request.value(forHTTPHeaderField: "x-supportdesk-key") == "secret-key-123")
        #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
        #expect(StubProtocol.seenBodies.first == report.jsonData)
        #expect(StubProtocol.seen.count == 1)
    }

    @Test("every answer maps to an outcome that never carries the key or the address")
    func outcomes() async throws {
        let cases: [(Int, String, ReportOutcome)] = [
            (400, #"{"error":"subject: too short"}"#, .rejected("subject: too short")),
            (400, "garbage", .rejected("The report was not accepted.")),
            (401, "{}", .unauthorized),
            (429, #"{"error":"Too many reports."}"#, .rateLimited),
            (500, "oops", .failed),
            (201, "not json", .sent(id: ""))
        ]
        for (status, json, expected) in cases {
            respond(status, json)
            let live = try #require(sender())
            let outcome = await live.send(report)
            #expect(outcome == expected)
            #expect(!"\(outcome)".contains("secret-key-123"))
            #expect(!"\(outcome)".contains("support.test"))
        }
    }

    @Test("a network error is a failure")
    func networkError() async throws {
        StubProtocol.seen = []
        StubProtocol.handler = nil
        let live = try #require(sender())
        let outcome = await live.send(report)
        #expect(outcome == .failed)
    }
}
