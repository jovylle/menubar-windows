// DockEdgeRule tests: an edge is skipped only when an auto-hidden Dock reveals there and reserves no space.

import CoreGraphics
import Testing
@testable import MenubarWindowsCore

@Suite("Dock edge rule")
struct DockEdgeRuleTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let noInset = CGRect(x: 0, y: 0, width: 1000, height: 775)

    @Test func orientationParsesAndDefaultsToBottom() {
        #expect(DockEdgeRule.dockEdge(orientation: "left") == .left)
        #expect(DockEdgeRule.dockEdge(orientation: "RIGHT") == .right)
        #expect(DockEdgeRule.dockEdge(orientation: "bottom") == .bottom)
        #expect(DockEdgeRule.dockEdge(orientation: nil) == .bottom)
        #expect(DockEdgeRule.dockEdge(orientation: "sideways") == .bottom)
    }

    @Test func insetIsMeasuredPerEdge() {
        let visible = CGRect(x: 70, y: 60, width: 900, height: 715)
        #expect(DockEdgeRule.inset(edge: .left, screenFrame: screen, visibleFrame: visible) == 70)
        #expect(DockEdgeRule.inset(edge: .right, screenFrame: screen, visibleFrame: visible) == 30)
        #expect(DockEdgeRule.inset(edge: .bottom, screenFrame: screen, visibleFrame: visible) == 60)
    }

    @Test func autoHiddenDockSkipsItsEdge() {
        let reason = DockEdgeRule.skipReason(
            edge: .bottom, dockEdge: .bottom, autoHide: true, screenFrame: screen, visibleFrame: noInset
        )
        #expect(reason?.contains("bottom") == true)
    }

    @Test func autoHiddenDockLeavesOtherEdgesAlone() {
        for edge in [EdgeBarEdge.left, .right] {
            #expect(DockEdgeRule.skipReason(
                edge: edge, dockEdge: .bottom, autoHide: true, screenFrame: screen, visibleFrame: noInset
            ) == nil)
        }
    }

    @Test func visibleDockSkipsNothing() {
        let visible = CGRect(x: 0, y: 60, width: 1000, height: 715)
        #expect(DockEdgeRule.skipReason(
            edge: .bottom, dockEdge: .bottom, autoHide: false, screenFrame: screen, visibleFrame: visible
        ) == nil)
    }

    @Test func autoHideWithReservedSpaceOnThisDisplayIsNotSkipped() {
        // The Dock is set to auto-hide, but this display still reserves space on that edge.
        let visible = CGRect(x: 0, y: 60, width: 1000, height: 715)
        #expect(DockEdgeRule.skipReason(
            edge: .bottom, dockEdge: .bottom, autoHide: true, screenFrame: screen, visibleFrame: visible
        ) == nil)
    }
}
