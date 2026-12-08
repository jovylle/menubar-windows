// DiagnosticsSnapshot.swift
// The facts the Diagnostics window, `--diagnose` and the later "Report a problem" window all read. The app
// fills it from live state (DiagnosticsCollector.swift); Core only holds the values and turns them into
// findings and a summary line (Diagnostics.swift).
//
// Gotchas:
// - Core has no AppKit. Anything that needs AppKit, Accessibility or CoreGraphics is read by the app and
//   passed in as a plain value.
// - The snapshot holds NO window titles, app names or display names. Displays are numbered, windows are
//   counted. Keep it that way: the summary line is copied into bug reports.
// - `panelVisible` and `panelLevelOK` are nil when the process has no strips (the `--diagnose` command).

public struct DisplayFacts: Equatable, Sendable {
    /// Zero-based position in NSScreen.screens. Shown as "Display N" with N one-based.
    public let index: Int
    public let enabledInSettings: Bool
    /// The menu bar is reserved on this display (it is not auto-hidden).
    public let menuBarReserved: Bool
    public let hasNotch: Bool
    /// A strip region exists, ignoring full screen. False means the room beside the notch or the status
    /// icons is too small.
    public let regionFits: Bool
    /// A full-screen app is the only reason there is no strip region now.
    public let fullScreenHides: Bool
    /// Windows that belong on this display's strip, before the single-window rule.
    public let windowCount: Int
    public let panelVisible: Bool?
    public let panelLevelOK: Bool?

    public init(
        index: Int, enabledInSettings: Bool = true, menuBarReserved: Bool = true, hasNotch: Bool = false,
        regionFits: Bool = true, fullScreenHides: Bool = false, windowCount: Int = 0,
        panelVisible: Bool? = nil, panelLevelOK: Bool? = nil
    ) {
        self.index = index
        self.enabledInSettings = enabledInSettings
        self.menuBarReserved = menuBarReserved
        self.hasNotch = hasNotch
        self.regionFits = regionFits
        self.fullScreenHides = fullScreenHides
        self.windowCount = windowCount
        self.panelVisible = panelVisible
        self.panelLevelOK = panelLevelOK
    }
}

public struct DiagnosticsSnapshot: Equatable, Sendable {
    public let accessibilityGranted: Bool
    /// The app was started without access and got it while running.
    public let grantedAfterLaunch: Bool
    /// Windows Accessibility returned for other apps.
    public let axWindowCount: Int
    /// Ordinary windows of other apps that the system says are on screen (CoreGraphics). More than zero
    /// while `axWindowCount` is zero means a granted process that still reads nothing.
    public let systemWindowCount: Int
    public let displays: [DisplayFacts]
    public let hideWhenSingleWindow: Bool
    /// Seconds left of a "Hide for N seconds" request, or nil.
    public let hiddenForSeconds: Int?
    public let appVersion: String
    public let buildNumber: String
    public let osVersion: String
    public let architecture: String

    public init(
        accessibilityGranted: Bool = true, grantedAfterLaunch: Bool = false, axWindowCount: Int = 0,
        systemWindowCount: Int = 0, displays: [DisplayFacts] = [], hideWhenSingleWindow: Bool = false,
        hiddenForSeconds: Int? = nil, appVersion: String = "0.0.0", buildNumber: String = "0",
        osVersion: String = "0.0.0", architecture: String = "arm64"
    ) {
        self.accessibilityGranted = accessibilityGranted
        self.grantedAfterLaunch = grantedAfterLaunch
        self.axWindowCount = axWindowCount
        self.systemWindowCount = systemWindowCount
        self.displays = displays
        self.hideWhenSingleWindow = hideWhenSingleWindow
        self.hiddenForSeconds = hiddenForSeconds
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.osVersion = osVersion
        self.architecture = architecture
    }
}
