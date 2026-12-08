// EdgeBarGeometry tests: bars stay inside the visible frame, the bottom bar owns the corners, and the
// fitted rect never grows past its region.

import CoreGraphics
import Testing
@testable import MenubarWindowsCore

@Suite("Edge bar geometry")
struct EdgeBarGeometryTests {
    // A 1000x800 screen with a 25pt menu bar on top, nothing else reserved. Cocoa coordinates.
    private let visible = CGRect(x: 0, y: 0, width: 1000, height: 775)
    private let all: Set<EdgeBarEdge> = [.left, .right, .bottom]

    @Test func disabledEdgeHasNoRegion() {
        #expect(EdgeBarGeometry.region(edge: .left, visibleFrame: visible, enabled: [.right]) == nil)
    }

    @Test func leftBarSitsOnTheLeftEdgeBelowTheMenuBar() throws {
        let rect = try #require(EdgeBarGeometry.region(edge: .left, visibleFrame: visible, enabled: [.left]))
        #expect(rect == CGRect(x: 0, y: 0, width: 36, height: 775))
        #expect(rect.maxY <= visible.maxY)
    }

    @Test func rightBarSitsOnTheRightEdge() throws {
        let rect = try #require(EdgeBarGeometry.region(edge: .right, visibleFrame: visible, enabled: [.right]))
        #expect(rect == CGRect(x: 964, y: 0, width: 36, height: 775))
    }

    @Test func bottomBarSpansTheVisibleWidth() throws {
        let rect = try #require(EdgeBarGeometry.region(edge: .bottom, visibleFrame: visible, enabled: [.bottom]))
        #expect(rect == CGRect(x: 0, y: 0, width: 1000, height: 24))
    }

    @Test func bottomBarOwnsTheCorners() throws {
        let left = try #require(EdgeBarGeometry.region(edge: .left, visibleFrame: visible, enabled: all))
        let right = try #require(EdgeBarGeometry.region(edge: .right, visibleFrame: visible, enabled: all))
        let bottom = try #require(EdgeBarGeometry.region(edge: .bottom, visibleFrame: visible, enabled: all))
        #expect(left.minY == bottom.maxY)
        #expect(right.minY == bottom.maxY)
        #expect(!left.intersects(bottom))
        #expect(!right.intersects(bottom))
    }

    @Test func barsStayBesideAVisibleDock() throws {
        // Dock on the left reserves 70pt, Dock bottom would reserve y.
        let withDock = CGRect(x: 70, y: 60, width: 930, height: 715)
        let left = try #require(EdgeBarGeometry.region(edge: .left, visibleFrame: withDock, enabled: [.left]))
        let bottom = try #require(EdgeBarGeometry.region(edge: .bottom, visibleFrame: withDock, enabled: [.bottom]))
        #expect(left.minX == 70)
        #expect(bottom.minY == 60)
        #expect(bottom.minX == 70)
    }

    @Test func tooLittleRoomGivesNoRegion() {
        let tiny = CGRect(x: 0, y: 0, width: 500, height: 20)
        #expect(EdgeBarGeometry.region(edge: .left, visibleFrame: tiny, enabled: [.left]) == nil)
    }

    @Test func displayWithNegativeOriginKeepsItsOwnCoordinates() throws {
        let left = CGRect(x: -1200, y: 100, width: 1200, height: 875)
        let rect = try #require(EdgeBarGeometry.region(edge: .left, visibleFrame: left, enabled: [.left]))
        #expect(rect.minX == -1200)
        #expect(rect.minY == 100)
    }

    @Test func fittedSideBarIsCenteredAndTrimmed() {
        let region = CGRect(x: 0, y: 0, width: 36, height: 800)
        let fitted = EdgeBarGeometry.fitted(region: region, edge: .left, contentLength: 200)
        #expect(fitted == CGRect(x: 0, y: 300, width: 36, height: 200))
    }

    @Test func fittedBottomBarIsCenteredAndTrimmed() {
        let region = CGRect(x: 100, y: 10, width: 1000, height: 24)
        let fitted = EdgeBarGeometry.fitted(region: region, edge: .bottom, contentLength: 400)
        #expect(fitted == CGRect(x: 400, y: 10, width: 400, height: 24))
    }

    @Test func fittedNeverExceedsTheRegion() {
        let region = CGRect(x: 0, y: 0, width: 36, height: 300)
        #expect(EdgeBarGeometry.fitted(region: region, edge: .right, contentLength: 5000).height == 300)
    }

    @Test func triggerLineHugsTheOuterEdge() {
        let left = CGRect(x: 0, y: 0, width: 36, height: 800)
        #expect(EdgeBarGeometry.trigger(region: left, edge: .left) == CGRect(x: 0, y: 0, width: 2, height: 800))
        let right = CGRect(x: 964, y: 0, width: 36, height: 800)
        #expect(EdgeBarGeometry.trigger(region: right, edge: .right) == CGRect(x: 998, y: 0, width: 2, height: 800))
        let bottom = CGRect(x: 0, y: 0, width: 1000, height: 24)
        #expect(EdgeBarGeometry.trigger(region: bottom, edge: .bottom) == CGRect(x: 0, y: 0, width: 1000, height: 2))
    }

    @Test func reachCoversTheBarSpanPlusAMarginOnly() {
        let region = CGRect(x: 0, y: 0, width: 36, height: 800)
        let fitted = CGRect(x: 0, y: 300, width: 36, height: 200)
        #expect(EdgeBarGeometry.reach(region: region, fitted: fitted, edge: .left) == CGRect(x: 0, y: 252, width: 36, height: 296))
    }

    @Test func reachIsClampedToTheRegion() {
        let region = CGRect(x: 0, y: 0, width: 1000, height: 24)
        let fitted = CGRect(x: 10, y: 0, width: 980, height: 24)
        #expect(EdgeBarGeometry.reach(region: region, fitted: fitted, edge: .bottom) == region)
    }

    @Test func sideBarsKeepTheCornerWhenTheBottomBarHasNoRoom() throws {
        // Too narrow for the bottom bar: it gets no region, so the side bar must not give up its bottom 24pt.
        let narrow = CGRect(x: 0, y: 0, width: 40, height: 775)
        #expect(EdgeBarGeometry.region(edge: .bottom, visibleFrame: narrow, enabled: all) == nil)
        let left = try #require(EdgeBarGeometry.region(edge: .left, visibleFrame: narrow, enabled: all))
        #expect(left.minY == 0)
    }
}
