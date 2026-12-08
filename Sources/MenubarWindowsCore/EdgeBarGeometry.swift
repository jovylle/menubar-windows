// EdgeBarGeometry.swift
// Where each edge bar sits on a screen, from the screen's frame and its visible frame (the part not taken
// by the menu bar or a visible Dock). All rectangles are in Cocoa coordinates (bottom-left origin).
//
// Gotchas:
// - A bar lives inside the visible frame, so it never covers the menu bar or a visible Dock. An
//   auto-hidden Dock reserves nothing; DockEdgeRule decides whether that edge is skipped.
// - The bottom bar owns the two bottom corners: when it is on, the side bars end above it.
// - `region` is the whole strip of the edge where a bar may sit. `fitted` trims it to the tabs and centers
//   it along the edge, so a bar covers no more than its tabs.
// - The trigger is a thin line on the outer edge of the region, limited to the span where the bar will appear
//   (`reach`). In hover mode the pointer resting in it reveals the bar (EdgeRevealState). With a visible Dock the
//   outer edge of the region is the line beside the Dock, not the screen edge, because the Dock owns the pointer there.

import CoreGraphics

public enum EdgeBarGeometry {
    /// Width of a side bar.
    public static let sideThickness: CGFloat = 36
    /// Height of the bottom bar.
    public static let bottomThickness: CGFloat = 24
    /// Thickness of the hover trigger line.
    public static let triggerThickness: CGFloat = 2

    public static func thickness(of edge: EdgeBarEdge) -> CGFloat {
        edge.isSide ? sideThickness : bottomThickness
    }

    /// The strip of the screen an edge bar may use, or nil when the edge is not enabled or has no room.
    /// - Parameters:
    ///   - enabled: every edge that is on and not skipped on this display.
    public static func region(
        edge: EdgeBarEdge,
        visibleFrame: CGRect,
        enabled: Set<EdgeBarEdge>
    ) -> CGRect? {
        guard enabled.contains(edge) else { return nil }
        // Side bars only give up the corner when the bottom bar really gets a region (enough width).
        let bottomExists = enabled.contains(.bottom) && visibleFrame.width >= EdgeTabLayout.minimumBarLength
        let bottomHeight = bottomExists ? bottomThickness : 0
        let rect: CGRect
        switch edge {
        case .bottom:
            rect = CGRect(x: visibleFrame.minX, y: visibleFrame.minY, width: visibleFrame.width, height: bottomThickness)
        case .left:
            rect = CGRect(
                x: visibleFrame.minX, y: visibleFrame.minY + bottomHeight,
                width: sideThickness, height: visibleFrame.height - bottomHeight
            )
        case .right:
            rect = CGRect(
                x: visibleFrame.maxX - sideThickness, y: visibleFrame.minY + bottomHeight,
                width: sideThickness, height: visibleFrame.height - bottomHeight
            )
        }
        // Too little room: a side bar needs room for at least one tab, a bottom bar for a short row.
        guard rect.width > 0, rect.height > 0 else { return nil }
        let along = edge.isSide ? rect.height : rect.width
        return along >= EdgeTabLayout.minimumBarLength ? rect : nil
    }

    /// `region` trimmed to `contentLength` along the edge and centered there. Never longer than the region.
    public static func fitted(region: CGRect, edge: EdgeBarEdge, contentLength: CGFloat) -> CGRect {
        if edge.isSide {
            let length = min(max(contentLength, 0), region.height)
            return CGRect(x: region.minX, y: region.midY - length / 2, width: region.width, height: length)
        }
        let length = min(max(contentLength, 0), region.width)
        return CGRect(x: region.midX - length / 2, y: region.minY, width: length, height: region.height)
    }

    /// The part of `region` that reveals the bar: the span of the fitted bar plus `margin` on both ends,
    /// so resting the pointer near where the bar will appear reveals it, not anywhere along the whole edge.
    public static func reach(region: CGRect, fitted: CGRect, edge: EdgeBarEdge, margin: CGFloat = 48) -> CGRect {
        if edge.isSide {
            let minY = max(region.minY, fitted.minY - margin)
            let maxY = min(region.maxY, fitted.maxY + margin)
            return CGRect(x: region.minX, y: minY, width: region.width, height: max(0, maxY - minY))
        }
        let minX = max(region.minX, fitted.minX - margin)
        let maxX = min(region.maxX, fitted.maxX + margin)
        return CGRect(x: minX, y: region.minY, width: max(0, maxX - minX), height: region.height)
    }

    /// The hover trigger: a thin line along the outer edge of `region`.
    public static func trigger(region: CGRect, edge: EdgeBarEdge) -> CGRect {
        switch edge {
        case .left:
            return CGRect(x: region.minX, y: region.minY, width: triggerThickness, height: region.height)
        case .right:
            return CGRect(x: region.maxX - triggerThickness, y: region.minY, width: triggerThickness, height: region.height)
        case .bottom:
            return CGRect(x: region.minX, y: region.minY, width: region.width, height: triggerThickness)
        }
    }
}
