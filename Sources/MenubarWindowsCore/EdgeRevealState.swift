// EdgeRevealState.swift
// The show and hide timing of one hover-reveal edge bar. Pure: the app feeds it the pointer's position
// (inside the trigger line, inside the bar) and the time, and reads back whether the bar is shown.
//
// Gotchas:
// - Show: the pointer must rest in the trigger for `showDelay`. Brushing past the edge shows nothing.
// - Hide: the pointer must be outside both the trigger and the bar for `hideDelay`. Coming back in time
//   cancels the hide, so a small slip off the bar does not close it.
// - Nothing in here reads a clock. `nextDeadline` says when the state changes on its own, so the app can
//   schedule one timer instead of polling.

public struct EdgeRevealState: Equatable, Sendable {
    public static let showDelay: Double = 0.15
    public static let hideDelay: Double = 0.5

    public private(set) var isVisible = false
    private var enteredTriggerAt: Double?
    private var leftBarAt: Double?

    public init() {}

    /// Feeds one observation. `now` is any steadily increasing time in seconds.
    public mutating func update(now: Double, inTrigger: Bool, inBar: Bool) {
        if isVisible {
            if inTrigger || inBar {
                leftBarAt = nil
            } else {
                let since = leftBarAt ?? now
                leftBarAt = since
                if now - since >= Self.hideDelay {
                    isVisible = false
                    leftBarAt = nil
                    enteredTriggerAt = nil
                }
            }
        } else if inTrigger {
            let since = enteredTriggerAt ?? now
            enteredTriggerAt = since
            if now - since >= Self.showDelay {
                isVisible = true
                enteredTriggerAt = nil
                leftBarAt = nil
            }
        } else {
            enteredTriggerAt = nil
        }
    }

    /// The time at which the state changes by itself if the pointer stays where it is, or nil when it will not.
    public var nextDeadline: Double? {
        if isVisible { return leftBarAt.map { $0 + Self.hideDelay } }
        return enteredTriggerAt.map { $0 + Self.showDelay }
    }

    /// Forgets any pending show or hide and hides the bar (used when the bar is turned off or the display changes).
    public mutating func reset() {
        self = EdgeRevealState()
    }
}
