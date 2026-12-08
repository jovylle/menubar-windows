// EdgeTabLayout.swift
// How the tabs of one edge bar are laid out along the bar: how many are shown, the "+N" count, the length
// of each tab, and whether labels are dropped. Pure, so every size rule is unit tested.
//
// Gotchas:
// - Side bars are a column of icon-only tabs, 28pt tall with 4pt between. Their names are tooltips and
//   VoiceOver labels. The bottom bar is a row; its tabs share the length and drop labels when narrow.
// - `maxTabs` is the same "Show up to N tabs" setting as the menu bar. The windows beyond it go to the
//   "+N" tab. A bar that cannot fit `maxTabs` tabs shows fewer and moves the rest to "+N" too.
// - Offsets are measured from the start of the bar: the top of a side bar, the left of the bottom bar.

import CoreGraphics

public struct EdgeTabLayout: Equatable, Sendable {
    public static let sideTabLength: CGFloat = 28
    public static let gap: CGFloat = 4
    public static let padding: CGFloat = 4
    public static let bottomMinTabLength: CGFloat = 36
    public static let bottomMaxTabLength: CGFloat = 180
    /// Below this length a bottom tab is icon only.
    public static let bottomLabelMinLength: CGFloat = 96
    /// A bar shorter than this along its edge is not drawn.
    public static let minimumBarLength: CGFloat = 2 * padding + bottomMinTabLength

    /// Windows that get their own tab.
    public let shownCount: Int
    /// Windows that moved into the "+N" tab. The "+N" tab exists when this is above zero.
    public let overflowCount: Int
    /// Length of one tab along the bar.
    public let tabLength: CGFloat
    /// True when tabs show no label.
    public let isIconOnly: Bool
    /// Length of the whole bar content, padding included.
    public let contentLength: CGFloat

    /// Tabs drawn, the "+N" tab included.
    public var slotCount: Int { shownCount + (overflowCount > 0 ? 1 : 0) }

    /// Distance from the start of the bar to the start of tab `index` (the "+N" tab is the last index).
    public func offset(ofSlot index: Int) -> CGFloat {
        Self.padding + CGFloat(index) * (tabLength + Self.gap)
    }

    /// - Parameters:
    ///   - windowCount: windows on this display, in tab order.
    ///   - maxTabs: the "Show up to N tabs" setting.
    ///   - availableLength: length of the bar's region along the edge.
    public static func make(
        edge: EdgeBarEdge,
        windowCount: Int,
        maxTabs: Int,
        availableLength: CGFloat
    ) -> EdgeTabLayout {
        let windows = max(windowCount, 0)
        let usable = max(availableLength - 2 * padding, 0)
        let minLength = edge.isSide ? sideTabLength : bottomMinTabLength
        // Most slots (tabs plus "+N") that fit at the minimum tab length.
        let fits = max(Int((usable + gap) / (minLength + gap)), 0)

        var shown = min(windows, max(maxTabs, 1))
        if shown + (windows > shown ? 1 : 0) > fits {
            // Too many slots: keep one for "+N" and fill the rest with tabs.
            shown = max(fits - 1, 0)
        }
        let overflow = windows - shown
        let slots = shown + (overflow > 0 ? 1 : 0)

        let length: CGFloat
        if edge.isSide {
            length = sideTabLength
        } else if slots == 0 {
            length = bottomMinTabLength
        } else {
            let share = (usable - CGFloat(slots - 1) * gap) / CGFloat(slots)
            length = min(max(share, bottomMinTabLength), bottomMaxTabLength)
        }
        let content = slots == 0
            ? 0
            : 2 * padding + CGFloat(slots) * length + CGFloat(slots - 1) * gap
        return EdgeTabLayout(
            shownCount: shown,
            overflowCount: overflow,
            tabLength: length,
            isIconOnly: edge.isSide || length < bottomLabelMinLength,
            contentLength: content
        )
    }
}
