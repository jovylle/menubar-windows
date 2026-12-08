// DockEdgeRule.swift
// Which edge bars step aside for the Dock. Pure: it takes the Dock's position and auto-hide flag (read
// from the com.apple.dock defaults by the app) and the measured insets of the visible frame.
//
// Gotchas:
// - A visible Dock reserves space in the visible frame, so a bar there sits beside it and nothing is skipped.
// - An auto-hidden Dock reserves nothing, but it reveals at the screen edge where a bar would sit. A bar on
//   that edge would take the pointer that reveals the Dock, so the edge is skipped on the display.
// - The inset is measured per display. A display where the Dock does reserve space is not skipped.

import CoreGraphics

public enum DockEdgeRule {
    /// Insets smaller than this count as "no space reserved".
    public static let reservedThreshold: CGFloat = 1

    /// The edge the Dock sits on, from the `orientation` default ("left", "right", "bottom"). Unknown is bottom,
    /// which is the macOS default when the key is missing.
    public static func dockEdge(orientation: String?) -> EdgeBarEdge {
        orientation.flatMap { EdgeBarEdge(rawValue: $0.lowercased()) } ?? .bottom
    }

    /// Space the visible frame leaves free at `edge`, in points.
    public static func inset(edge: EdgeBarEdge, screenFrame: CGRect, visibleFrame: CGRect) -> CGFloat {
        switch edge {
        case .left: return visibleFrame.minX - screenFrame.minX
        case .right: return screenFrame.maxX - visibleFrame.maxX
        case .bottom: return visibleFrame.minY - screenFrame.minY
        }
    }

    /// Why `edge` is skipped on this display, or nil when a bar may be drawn there.
    public static func skipReason(
        edge: EdgeBarEdge,
        dockEdge: EdgeBarEdge,
        autoHide: Bool,
        screenFrame: CGRect,
        visibleFrame: CGRect
    ) -> String? {
        guard autoHide, edge == dockEdge else { return nil }
        let reserved = inset(edge: edge, screenFrame: screenFrame, visibleFrame: visibleFrame)
        guard reserved < reservedThreshold else { return nil }
        return "Dock auto-hide is on for the \(edge.rawValue) edge, and the Dock reveals there"
    }
}
