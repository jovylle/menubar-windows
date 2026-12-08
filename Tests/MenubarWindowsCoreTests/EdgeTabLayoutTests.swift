// EdgeTabLayout tests: tab counts, the "+N" overflow, tab lengths and the icon-only rule.

import CoreGraphics
import Testing
@testable import MenubarWindowsCore

@Suite("Edge tab layout")
struct EdgeTabLayoutTests {
    @Test func noWindowsMeansNoContent() {
        let layout = EdgeTabLayout.make(edge: .left, windowCount: 0, maxTabs: 8, availableLength: 800)
        #expect(layout.slotCount == 0)
        #expect(layout.contentLength == 0)
    }

    @Test func sideTabsAreIconOnlyAndFixedLength() {
        let layout = EdgeTabLayout.make(edge: .left, windowCount: 3, maxTabs: 8, availableLength: 800)
        #expect(layout.shownCount == 3)
        #expect(layout.overflowCount == 0)
        #expect(layout.tabLength == 28)
        #expect(layout.isIconOnly)
        // 4 padding + 3 tabs of 28 + 2 gaps of 4 + 4 padding.
        let expected: CGFloat = 100
        #expect(layout.contentLength == expected)
    }

    @Test func windowsBeyondMaxTabsGoToPlusN() {
        let layout = EdgeTabLayout.make(edge: .right, windowCount: 11, maxTabs: 8, availableLength: 800)
        #expect(layout.shownCount == 8)
        #expect(layout.overflowCount == 3)
        #expect(layout.slotCount == 9)
    }

    @Test func aShortSideBarShowsFewerTabsAndKeepsPlusN() {
        // Room for (100 - 8 + 4) / 32 = 3 slots: two tabs and the +N tab.
        let layout = EdgeTabLayout.make(edge: .left, windowCount: 6, maxTabs: 8, availableLength: 100)
        #expect(layout.shownCount == 2)
        #expect(layout.overflowCount == 4)
        #expect(layout.slotCount == 3)
        #expect(layout.contentLength <= 100)
    }

    @Test func everythingFitsWithoutPlusNWhenThereIsRoom() {
        let layout = EdgeTabLayout.make(edge: .left, windowCount: 3, maxTabs: 8, availableLength: 3 * 32 + 8)
        #expect(layout.overflowCount == 0)
        #expect(layout.shownCount == 3)
    }

    @Test func slotOffsetsAdvanceByTabAndGap() {
        let layout = EdgeTabLayout.make(edge: .left, windowCount: 3, maxTabs: 8, availableLength: 800)
        #expect(layout.offset(ofSlot: 0) == 4)
        #expect(layout.offset(ofSlot: 1) == 36)
        #expect(layout.offset(ofSlot: 2) == 68)
    }

    @Test func bottomTabsShareTheLengthUpToTheCap() {
        let few = EdgeTabLayout.make(edge: .bottom, windowCount: 2, maxTabs: 8, availableLength: 1200)
        #expect(few.tabLength == 180)
        #expect(!few.isIconOnly)
        let many = EdgeTabLayout.make(edge: .bottom, windowCount: 8, maxTabs: 8, availableLength: 800)
        // (800 - 8 - 28) / 8 = 95.5, just under the label threshold.
        #expect(many.tabLength == 95.5)
        #expect(many.isIconOnly)
    }

    @Test func crowdedBottomBarKeepsAMinimumLengthAndOverflows() {
        let layout = EdgeTabLayout.make(edge: .bottom, windowCount: 12, maxTabs: 12, availableLength: 300)
        #expect(layout.tabLength >= EdgeTabLayout.bottomMinTabLength)
        #expect(layout.overflowCount > 0)
        #expect(layout.contentLength <= 300)
        #expect(layout.shownCount + layout.overflowCount == 12)
    }

    @Test func contentNeverExceedsTheRegion() {
        for edge in EdgeBarEdge.allCases {
            for available in stride(from: 60, through: 900, by: 37) {
                let layout = EdgeTabLayout.make(
                    edge: edge, windowCount: 12, maxTabs: 12, availableLength: CGFloat(available)
                )
                #expect(layout.contentLength <= CGFloat(available))
                #expect(layout.shownCount + layout.overflowCount == 12)
            }
        }
    }
}
