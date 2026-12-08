// AppRelauncher.swift
// Starts a fresh copy of the running .app and quits this one. Used after Accessibility is granted.
//
// Gotchas:
// - A detached shell waits a second, then runs `open` on the bundle path. The path is passed as an
//   argument ($0), never spliced into the script, so a path with spaces or quotes is safe.
// - The wait lets this process exit first, so the two copies do not overlap.
// - Only call it for a real .app bundle (GrantRelaunch checks `isBundled`).

import AppKit

enum AppRelauncher {
    static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundleURL.path]
        do {
            try process.run()
        } catch {
            return
        }
        NSApp.terminate(nil)
    }
}
