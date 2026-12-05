// GrantRelaunch.swift
// When to relaunch the app after Accessibility is granted while it runs. A process that gains trust
// mid-run can read incomplete window lists until it restarts, so the app restarts itself once.
//
// Gotchas:
// - Relaunch only on the transition: not trusted at launch, trusted now. A process that started trusted
//   never relaunches, so a normal start cannot loop.
// - The cooldown is a second guard. The time of the last relaunch is stored, and no new relaunch happens
//   within `cooldown` of it, even if the trust state flickers or the new process somehow starts untrusted.
// - A future timestamp (clock change) counts as inside the cooldown, so a bad clock cannot cause a loop.
// - Only a real .app bundle relaunches (`isBundled`). A bare `swift run` binary has no bundle to reopen.

import Foundation

public enum GrantRelaunch {
    /// No second relaunch within this many seconds of the last one.
    public static let cooldown: TimeInterval = 120

    public static func shouldRelaunch(
        launchedTrusted: Bool, trustedNow: Bool, isBundled: Bool, isDemo: Bool,
        lastRelaunch: Date?, now: Date
    ) -> Bool {
        guard !isDemo, isBundled, !launchedTrusted, trustedNow else { return false }
        guard let lastRelaunch else { return true }
        let elapsed = now.timeIntervalSince(lastRelaunch)
        return elapsed >= cooldown
    }
}
