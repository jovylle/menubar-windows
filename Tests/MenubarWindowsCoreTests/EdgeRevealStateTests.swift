// EdgeRevealState tests: the 0.15s show dwell, the 0.5s hide delay, and their cancellations.

import Testing
@testable import MenubarWindowsCore

@Suite("Edge reveal state")
struct EdgeRevealStateTests {
    @Test func startsHidden() {
        let state = EdgeRevealState()
        #expect(!state.isVisible)
        #expect(state.nextDeadline == nil)
    }

    @Test func restingInTheTriggerShowsTheBarAfterTheDwell() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        #expect(!state.isVisible)
        #expect(state.nextDeadline == EdgeRevealState.showDelay)
        state.update(now: 0.1, inTrigger: true, inBar: false)
        #expect(!state.isVisible)
        state.update(now: 0.15, inTrigger: true, inBar: false)
        #expect(state.isVisible)
    }

    @Test func brushingPastTheEdgeShowsNothing() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        state.update(now: 0.05, inTrigger: false, inBar: false)
        state.update(now: 0.2, inTrigger: true, inBar: false)
        // The dwell restarted at 0.2, so 0.25 is still early.
        state.update(now: 0.25, inTrigger: true, inBar: false)
        #expect(!state.isVisible)
        state.update(now: 0.5, inTrigger: true, inBar: false)
        #expect(state.isVisible)
    }

    @Test func barHidesHalfASecondAfterThePointerLeaves() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        state.update(now: 0.2, inTrigger: true, inBar: false)
        #expect(state.isVisible)
        state.update(now: 1.0, inTrigger: false, inBar: false)
        #expect(state.isVisible)
        #expect(state.nextDeadline == 1.5)
        state.update(now: 1.4, inTrigger: false, inBar: false)
        #expect(state.isVisible)
        state.update(now: 1.5, inTrigger: false, inBar: false)
        #expect(!state.isVisible)
        #expect(state.nextDeadline == nil)
    }

    @Test func returningToTheBarCancelsTheHide() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        state.update(now: 0.2, inTrigger: true, inBar: false)
        state.update(now: 1.0, inTrigger: false, inBar: false)
        state.update(now: 1.3, inTrigger: false, inBar: true)
        state.update(now: 1.4, inTrigger: false, inBar: false)
        // The hide delay restarted at 1.4, so 1.8 is still early.
        state.update(now: 1.8, inTrigger: false, inBar: false)
        #expect(state.isVisible)
        state.update(now: 1.9, inTrigger: false, inBar: false)
        #expect(!state.isVisible)
    }

    @Test func pointerInsideTheBarKeepsItOpenIndefinitely() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        state.update(now: 0.2, inTrigger: true, inBar: false)
        state.update(now: 100, inTrigger: false, inBar: true)
        #expect(state.isVisible)
        #expect(state.nextDeadline == nil)
    }

    @Test func resetHidesAndForgets() {
        var state = EdgeRevealState()
        state.update(now: 0, inTrigger: true, inBar: false)
        state.update(now: 0.2, inTrigger: true, inBar: false)
        state.reset()
        #expect(!state.isVisible)
        #expect(state.nextDeadline == nil)
    }
}
