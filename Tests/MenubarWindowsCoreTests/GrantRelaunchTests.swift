// GrantRelaunchTests.swift
// Swift Testing. The app relaunches once when access arrives mid-run, and never loops.

import Foundation
import Testing
@testable import MenubarWindowsCore

@Suite("Relaunch after grant")
struct GrantRelaunchTests {
    private let now = Date(timeIntervalSince1970: 10_000)

    private func decide(
        launchedTrusted: Bool = false, trustedNow: Bool = true, isBundled: Bool = true,
        isDemo: Bool = false, last: Date? = nil
    ) -> Bool {
        GrantRelaunch.shouldRelaunch(
            launchedTrusted: launchedTrusted, trustedNow: trustedNow, isBundled: isBundled,
            isDemo: isDemo, lastRelaunch: last, now: now
        )
    }

    @Test("access granted while running relaunches")
    func grantedWhileRunning() {
        #expect(decide())
    }

    @Test("a process that started with access never relaunches")
    func startedTrusted() {
        #expect(!decide(launchedTrusted: true))
    }

    @Test("no access, no relaunch")
    func stillUntrusted() {
        #expect(!decide(trustedNow: false))
    }

    @Test("a bare binary and demo mode never relaunch")
    func notBundledOrDemo() {
        #expect(!decide(isBundled: false))
        #expect(!decide(isDemo: true))
    }

    @Test("a relaunch inside the cooldown is refused, one after it is allowed")
    func cooldown() {
        #expect(!decide(last: now.addingTimeInterval(-30)))
        #expect(!decide(last: now.addingTimeInterval(-119)))
        #expect(decide(last: now.addingTimeInterval(-120)))
        #expect(decide(last: now.addingTimeInterval(-3_600)))
    }

    @Test("a stored time in the future counts as recent")
    func futureTime() {
        #expect(!decide(last: now.addingTimeInterval(500)))
    }
}
