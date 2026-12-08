// EdgeBarController.swift
// Owns the edge bar panels (left, right, bottom) of every display. AppDelegate hands it the ordered tabs of
// each display on every refresh; it lays them out (EdgeTabLayout), places the panels (EdgeBarGeometry) and, in
// hover mode, shows and hides each bar from the pointer position (EdgeRevealState).
//
// Gotchas:
// - The Dock's position and auto-hide come from the com.apple.dock defaults, read only. Nothing is written
//   there and no macOS setting changes. An edge where an auto-hidden Dock reveals is skipped (DockEdgeRule).
// - Hover mode reads the pointer with NSEvent.mouseLocation. A global mouseMoved monitor wakes it up while
//   the pointer is outside this app's windows. While the pointer is over a bar, no event arrives (macOS does not
//   send an app's own windows to its global monitor), so the hide deadline timer samples the pointer again
//   and a pointer that came back cancels the hide. A local monitor covers the pointer moving inside a bar.
// - The monitors exist only while at least one edge is on in hover mode, so an idle app does no work per move.
// - A pressed mouse button never reveals a hidden bar, so dragging a window to a screen edge does not pop it up.
// - Bars use the same window list, order and "Show up to N tabs" as the menu bar strip on the same display.
//   Full screen, "Hide for…" and the Displays setting apply to the bars as they apply to the strip.
// - Hover mode has no keyboard or VoiceOver path: a hidden bar is not on screen, so its tabs cannot be reached.
//   The menu bar strip stays the accessible way to every window; "Always visible" makes the bars reachable.
// - Reading the pointer position needs no extra permission. Accessibility, which the app already needs, is
//   only used by the tabs' actions.

import AppKit
import MenubarWindowsCore

/// The Dock's position and auto-hide, from its preferences (read only).
struct DockPrefs: Equatable {
    var edge: EdgeBarEdge
    var autoHide: Bool

    static func read() -> DockPrefs {
        // Demo mode never reads the real Dock: captures and tests get the same answer on every Mac.
        if DemoMode.isOn { return DockPrefs(edge: .bottom, autoHide: false) }
        let defaults = UserDefaults(suiteName: "com.apple.dock")
        return DockPrefs(
            edge: DockEdgeRule.dockEdge(orientation: defaults?.string(forKey: "orientation")),
            autoHide: defaults?.bool(forKey: "autohide") ?? false
        )
    }
}

/// What one edge gets on one display: a region to draw in, or the reason it is skipped.
struct EdgeBarPlan {
    let edge: EdgeBarEdge
    let region: NSRect?
    let skipReason: String?

    /// Plans for `edges` on `screen`. A skipped edge does not take part in the corner rule.
    static func make(edges: [EdgeBarEdge], screen: NSScreen, dock: DockPrefs) -> [EdgeBarPlan] {
        var skipped: [EdgeBarEdge: String] = [:]
        for edge in edges {
            skipped[edge] = DockEdgeRule.skipReason(
                edge: edge, dockEdge: dock.edge, autoHide: dock.autoHide,
                screenFrame: screen.frame, visibleFrame: screen.visibleFrame
            )
        }
        let enabled = Set(edges.filter { skipped[$0] == nil })
        return edges.map { edge in
            EdgeBarPlan(
                edge: edge,
                region: EdgeBarGeometry.region(edge: edge, visibleFrame: screen.visibleFrame, enabled: enabled),
                skipReason: skipped[edge]
            )
        }
    }
}

final class EdgeBarController {
    /// The tabs of one display, in tab order, before the "Show up to N tabs" limit.
    struct Display {
        let screen: NSScreen
        let displayID: String
        let models: [PillModel]
    }

    private struct Slot {
        let panel: EdgeBarPanel
        var reveal = EdgeRevealState()
        var trigger = NSRect.zero
        var barFrame = NSRect.zero
        var isActive = false
    }

    weak var actions: StripActions? {
        didSet { slots.values.forEach { $0.panel.bar.actions = actions } }
    }

    private let settings = Settings.shared
    private var slots: [String: Slot] = [:]
    private var monitors: [Any] = []
    private var deadlineTimer: Timer?
    private var scheduledDeadline: Double?
    private var dock = DockPrefs.read()

    deinit { stopMonitors() }

    // MARK: Update

    /// Rebuilds the bars from the current tabs. Call on every refresh and when settings change.
    /// - Parameter suppressed: true while "Hide for…" is running; every bar steps aside.
    func update(displays: [Display], suppressed: Bool, fullScreenFrames: [CGRect?]) {
        let edges = settings.edgeBarEdges
        // Off (the default): nothing to read, lay out or watch. Hide any bar left from before the setting changed.
        if edges.isEmpty, slots.isEmpty {
            stopMonitors()
            return
        }
        dock = DockPrefs.read()
        var live = Set<String>()
        let appearance = PillAppearance.current()

        if !suppressed, !edges.isEmpty {
            for display in displays where settings.isDisplayEnabled(display.displayID) {
                if settings.hideInFullScreen,
                   FullScreenRule.hidesStrip(screenFrame: display.screen.frame, fullScreenFrames: fullScreenFrames) {
                    continue
                }
                guard !display.models.isEmpty else { continue }
                for plan in EdgeBarPlan.make(edges: edges, screen: display.screen, dock: dock) {
                    guard let region = plan.region else { continue }
                    let key = "\(display.displayID)|\(plan.edge.rawValue)"
                    live.insert(key)
                    apply(plan.edge, region: region, display: display, key: key, appearance: appearance)
                }
            }
        }

        let presentDisplays = Set(displays.map(\.displayID))
        for key in Array(slots.keys) where !live.contains(key) {
            slots[key]?.panel.setShown(false, animated: false)
            slots[key]?.reveal.reset()
            slots[key]?.isActive = false
            // A display that is gone takes its panels with it.
            if let id = key.split(separator: "|").first, !presentDisplays.contains(String(id)) {
                slots[key]?.panel.orderOut(nil)
                slots[key] = nil
            }
        }
        let needsPointer = settings.edgeBarVisibility == .hover && !live.isEmpty
        if needsPointer { startMonitors() } else { stopMonitors() }
        evaluate()
    }

    private func apply(_ edge: EdgeBarEdge, region: NSRect, display: Display, key: String, appearance: PillAppearance) {
        var slot = slots[key] ?? Slot(panel: makePanel(edge))
        let length = edge.isSide ? region.height : region.width
        let layout = EdgeTabLayout.make(
            edge: edge, windowCount: display.models.count, maxTabs: settings.maxTabs, availableLength: length
        )
        guard layout.slotCount > 0 else {
            slot.isActive = false
            slots[key] = slot
            return
        }
        let shown = Array(display.models.prefix(layout.shownCount))
        let overflow = Array(display.models.dropFirst(layout.shownCount))
        let fitted = EdgeBarGeometry.fitted(region: region, edge: edge, contentLength: layout.contentLength)
        slot.panel.place(at: fitted)
        slot.panel.bar.update(shown, overflow: overflow, layout: layout, appearance: appearance)
        slot.trigger = EdgeBarGeometry.trigger(
            region: EdgeBarGeometry.reach(region: region, fitted: fitted, edge: edge), edge: edge
        )
        slot.barFrame = fitted
        slot.isActive = true
        slots[key] = slot
    }

    private func makePanel(_ edge: EdgeBarEdge) -> EdgeBarPanel {
        let panel = EdgeBarPanel(edge: edge)
        panel.bar.actions = actions
        return panel
    }

    /// Redraws every tab on the next update (after a settings, appearance or permission change).
    func invalidate() {
        slots.values.forEach { $0.panel.bar.invalidate() }
    }

    // MARK: Pointer

    /// Samples the pointer and shows or hides each bar. Safe to call at any time.
    func evaluate() {
        let mouse = NSEvent.mouseLocation
        let pressed = NSEvent.pressedMouseButtons != 0
        let now = ProcessInfo.processInfo.systemUptime
        let always = settings.edgeBarVisibility == .always
        var deadline: Double?

        for key in Array(slots.keys) {
            guard var slot = slots[key] else { continue }
            defer { slots[key] = slot }
            guard slot.isActive else {
                slot.panel.setShown(false, animated: false)
                continue
            }
            if always {
                slot.reveal.reset()
                slot.panel.setShown(true, animated: false)
                continue
            }
            let inTrigger = !(pressed && !slot.reveal.isVisible) && slot.trigger.insetBy(dx: -1, dy: -1).contains(mouse)
            let inBar = slot.reveal.isVisible && slot.barFrame.insetBy(dx: -2, dy: -2).contains(mouse)
            slot.reveal.update(now: now, inTrigger: inTrigger, inBar: inBar)
            slot.panel.setShown(slot.reveal.isVisible, animated: true)
            if let next = slot.reveal.nextDeadline { deadline = min(deadline ?? next, next) }
        }
        scheduleDeadline(deadline, now: now)
    }

    private func scheduleDeadline(_ deadline: Double?, now: Double) {
        guard deadline != scheduledDeadline else { return }
        scheduledDeadline = deadline
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        guard let deadline else { return }
        let delay = max(deadline - now, 0.01)
        deadlineTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.scheduledDeadline = nil
            self?.evaluate()
        }
    }

    private func startMonitors() {
        guard monitors.isEmpty else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] _ in
            self?.evaluate()
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] event in
            self?.evaluate()
            return event
        }) {
            monitors.append(local)
        }
    }

    private func stopMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        scheduledDeadline = nil
    }
}
