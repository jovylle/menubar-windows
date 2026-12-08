// EdgeBarEdge tests: the stored edge set is parsed safely and kept in a fixed order.

import Testing
@testable import MenubarWindowsCore

@Suite("Edge bar edges")
struct EdgeBarEdgeTests {
    @Test func emptyMeansOff() {
        #expect(EdgeBarEdge.parse([]).isEmpty)
    }

    @Test func unknownNamesAreDropped() {
        #expect(EdgeBarEdge.parse(["left", "top", "middle", ""]) == [.left])
    }

    @Test func repeatsAreRemovedAndOrderIsFixed() {
        #expect(EdgeBarEdge.parse(["bottom", "left", "bottom", "right"]) == [.left, .right, .bottom])
    }

    @Test func namesAreCaseInsensitive() {
        #expect(EdgeBarEdge.parse(["LEFT", "Bottom"]) == [.left, .bottom])
    }

    @Test func serializeRoundTrips() {
        let edges: [EdgeBarEdge] = [.bottom, .left]
        #expect(EdgeBarEdge.serialize(edges) == ["left", "bottom"])
        #expect(EdgeBarEdge.parse(EdgeBarEdge.serialize(edges)) == [.left, .bottom])
    }

    @Test func onlyLeftAndRightAreSides() {
        #expect(EdgeBarEdge.left.isSide && EdgeBarEdge.right.isSide && !EdgeBarEdge.bottom.isSide)
    }
}
