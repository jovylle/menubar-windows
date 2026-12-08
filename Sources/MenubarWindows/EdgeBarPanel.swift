// EdgeBarPanel.swift
// One borderless, non-activating panel per display and edge (left, right, bottom). The panel is a fixed
// clip; the bar (EdgeBarView) inside it slides in and out, so a bar never draws outside its own region.
//
// Gotchas:
// - Level .statusBar sits above normal windows and the Dock but below the pop-up menus the bar opens, so
//   its context and "+N" menus are never hidden behind it.
// - canBecomeKey is false, so clicking a tab never takes focus from the app the user is working in.
// - The bar stays inside the screen's visible frame (EdgeBarGeometry), so, unlike the menu bar strip,
//   AppKit's frame constraint never moves it and no constrainFrameRect override is needed.
// - The bar view has a 0.01-alpha fill, so clicks on the gaps between tabs do not fall through to the
//   window behind. The panel itself is only shown while the bar is, so nothing invisible blocks the edge.
// - The slide animates the bar view inside the panel, never the panel frame. A panel animated past a
//   screen edge would show up on the neighbouring display.
// - `setShown` is idempotent: the refresh timer, the mouse monitor and the reveal deadline all call it, and
//   a hide animation that was cancelled by a quick return of the pointer must not order the panel out.

import AppKit
import MenubarWindowsCore

final class EdgeBarPanel: NSPanel {
    let edge: EdgeBarEdge
    let bar: EdgeBarView
    private let clip = NSView()
    /// What the panel is heading to. Guards the hide completion against a show that came after it.
    private(set) var wantsShown = false
    private static let slideDuration: TimeInterval = 0.14

    init(edge: EdgeBarEdge) {
        self.edge = edge
        bar = EdgeBarView(edge: edge)
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true
        clip.addSubview(bar)
        contentView = clip
        setAccessibilityLabel("\(AppInfo.displayName) \(edge.rawValue) window tabs")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Where the bar sits inside the panel when shown.
    private var restingFrame: NSRect { clip.bounds }

    /// The bar's frame when slid out of view, toward the screen edge it belongs to.
    private var hiddenFrame: NSRect {
        let rest = restingFrame
        switch edge {
        case .left: return rest.offsetBy(dx: -rest.width, dy: 0)
        case .right: return rest.offsetBy(dx: rest.width, dy: 0)
        case .bottom: return rest.offsetBy(dx: 0, dy: -rest.height)
        }
    }

    /// Moves the panel to `frame` (a no-op when unchanged) and keeps the bar filling it when shown.
    func place(at frame: NSRect) {
        if self.frame != frame { setFrame(frame, display: true) }
        clip.frame = NSRect(origin: .zero, size: frame.size)
        if wantsShown { bar.frame = restingFrame }
    }

    /// Shows or hides the bar. `animated` slides it; otherwise it appears or disappears at once.
    func setShown(_ shown: Bool, animated: Bool) {
        guard shown != wantsShown || (shown && !isVisible) else { return }
        wantsShown = shown
        if shown {
            if !isVisible {
                bar.frame = animated ? hiddenFrame : restingFrame
                orderFrontRegardless()
            }
            slide(to: restingFrame, animated: animated, completion: nil)
        } else {
            slide(to: hiddenFrame, animated: animated) { [weak self] in
                guard let self, !self.wantsShown else { return }
                self.orderOut(nil)
            }
        }
    }

    private func slide(to target: NSRect, animated: Bool, completion: (() -> Void)?) {
        guard animated, isVisible else {
            bar.frame = target
            completion?()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.slideDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bar.animator().frame = target
        }, completionHandler: completion)
    }
}
