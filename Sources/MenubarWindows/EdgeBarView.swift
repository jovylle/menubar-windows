// EdgeBarView.swift
// The drawn bar of one edge: a translucent rounded backing and one EdgeTabView per tab. Side bars are a
// column of icon-only tabs, the bottom bar is a row with the usual labels. Clicks raise windows through the
// same PillModel actions the menu bar tabs use.
//
// Gotchas:
// - The view is flipped, so slot 0 is the top of a side bar and the left of the bottom bar, matching
//   EdgeTabLayout's offsets.
// - Tabs are rebuilt only when their keys, labels, flags, the layout or the appearance change, so the 0.5s
//   refresh does not flicker. `invalidate()` forces a rebuild after a settings or permission change.
// - Right-click is handled here, not by the tab: the menu is the strip's menu (TabMenu) with the same Pin,
//   Rename, Close and Minimize items, minus Quit. Middle-click closes, like on a menu bar tab.
// - The "+N" tab opens a menu of the windows that did not get a tab. It is the last slot.
// - Tab colors come from TabPalette (Core), so contrast stays at 4.5:1 or more in light, dark and Pure
//   black, the same table the menu bar tabs use. The active marker is a 2pt accent line on the side of the
//   tab that faces the screen edge.
// - Edge bars do not reorder by dragging. The order is the menu bar's order on the same display.

import AppKit
import MenubarWindowsCore

final class EdgeTabView: NSView {
    let model: PillModel
    private let edge: EdgeBarEdge
    private let isIconOnly: Bool
    private let appearanceStyle: PillAppearance
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let marker = NSView()
    private static let font = NSFont.systemFont(ofSize: StripLayout.pillFontSize, weight: .medium)
    private static let cornerRadius: CGFloat = 6

    init(model: PillModel, edge: EdgeBarEdge, isIconOnly: Bool, appearance: PillAppearance) {
        self.model = model
        self.edge = edge
        self.isIconOnly = isIconOnly
        appearanceStyle = appearance
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.masksToBounds = true

        iconView.image = model.icon
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.isHidden = model.icon == nil
        iconView.alphaValue = model.isMinimized ? CGFloat(TabPalette.minimizedIconAlpha) : 1
        addSubview(iconView)

        label.stringValue = model.text
        label.font = Self.font
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        // Icon-only tabs, and any tab without an icon that has no room, show no label. The "+N" tab has no
        // icon, so its text is its content and it keeps the label in every bar.
        label.isHidden = model.text.isEmpty || (isIconOnly && model.icon != nil)
        addSubview(label)

        if model.isActive && appearance.indicator.showsUnderline {
            marker.wantsLayer = true
            marker.layer?.backgroundColor = appearance.accent.cgColor
            addSubview(marker)
        }

        let description = model.isMinimized ? "\(model.accessibilityText) (minimized)" : model.accessibilityText
        toolTip = description
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(description)
        if model.isActive { setAccessibilityValue("Active window") }
        applyColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private var isLightAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua
    }

    private func applyColors() {
        let colors = TabPalette.colors(
            pureBlack: appearanceStyle.theme == .black,
            light: isLightAppearance,
            active: model.isActive,
            activeFill: appearanceStyle.indicator.showsFill
        )
        layer?.backgroundColor = NSColor(white: colors.fill.white, alpha: colors.fill.alpha).cgColor
        label.textColor = NSColor(white: colors.text.white, alpha: colors.text.alpha)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        let markerThickness: CGFloat = 2
        switch edge {
        case .left: marker.frame = NSRect(x: 0, y: 0, width: markerThickness, height: bounds.height)
        case .right: marker.frame = NSRect(x: bounds.width - markerThickness, y: 0, width: markerThickness, height: bounds.height)
        // This view is not flipped, so y = 0 is the bottom, the side that faces the screen edge.
        case .bottom: marker.frame = NSRect(x: 0, y: 0, width: bounds.width, height: markerThickness)
        }
        let size = StripLayout.iconSize
        let showsLabel = !label.isHidden
        let padding: CGFloat = 8
        var x = showsLabel ? padding : (bounds.width - size) / 2
        if !iconView.isHidden {
            iconView.frame = NSRect(x: x, y: (bounds.height - size) / 2, width: size, height: size)
            x += size + 6
        } else if showsLabel {
            x = padding
        }
        if showsLabel {
            let height: CGFloat = 16
            if iconView.isHidden {
                // Text-only ("+N"): centered.
                label.sizeToFit()
                let width = min(label.frame.width, bounds.width - padding)
                label.frame = NSRect(x: (bounds.width - width) / 2, y: (bounds.height - height) / 2, width: width, height: height)
            } else {
                label.frame = NSRect(x: x, y: (bounds.height - height) / 2, width: max(0, bounds.width - x - padding), height: height)
            }
        }
    }

    // MARK: Mouse

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A click fires on mouse-up inside the tab, so pressing and sliding off cancels it.
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        model.action()
    }

    override func mouseDown(with event: NSEvent) {}

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2, let middle = model.middleClick {
            middle()
        } else {
            super.otherMouseDown(with: event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        model.action()
        return true
    }
}

final class EdgeBarView: NSView {
    let edge: EdgeBarEdge
    private let tabMenu = TabMenu()
    var actions: StripActions? {
        get { tabMenu.actions }
        set { tabMenu.actions = newValue }
    }
    private let backing = NSVisualEffectView()
    private(set) var tabs: [EdgeTabView] = []
    private var overflowModels: [PillModel] = []
    private var signature = ""
    private var tabLayout = EdgeTabLayout.make(edge: .left, windowCount: 0, maxTabs: 1, availableLength: 0)

    init(edge: EdgeBarEdge) {
        self.edge = edge
        super.init(frame: .zero)
        wantsLayer = true
        // Keeps the gaps between tabs clickable, so a click there does not reach the window behind.
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.01).cgColor
        backing.material = .menu
        backing.blendingMode = .behindWindow
        backing.state = .active
        backing.wantsLayer = true
        backing.layer?.cornerRadius = 9
        backing.layer?.masksToBounds = true
        addSubview(backing)
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        backing.frame = bounds
        layoutTabs()
    }

    private func layoutTabs() {
        let thickness = EdgeBarGeometry.thickness(of: edge)
        let inset: CGFloat = 4
        for (index, tab) in tabs.enumerated() {
            let start = tabLayout.offset(ofSlot: index)
            tab.frame = edge.isSide
                ? NSRect(x: inset, y: start, width: max(0, bounds.width - 2 * inset), height: tabLayout.tabLength)
                : NSRect(x: start, y: inset, width: tabLayout.tabLength, height: max(0, min(bounds.height, thickness) - 2 * inset))
        }
    }

    /// Forces the next update to rebuild every tab (after an appearance, settings or permission change).
    func invalidate() { signature = "" }

    func update(_ models: [PillModel], overflow: [PillModel], layout: EdgeTabLayout, appearance: PillAppearance) {
        overflowModels = overflow
        let newSignature = (models + overflow)
            .map { "\($0.key)|\($0.text)|\($0.accessibilityText)|\($0.isActive)|\($0.isMinimized)" }
            .joined(separator: "\n")
            + "#\(overflow.count)#\(layout.tabLength)#\(layout.isIconOnly)#\(appearance.signature)"
        guard newSignature != signature else { return }
        signature = newSignature
        tabLayout = layout

        tabs.forEach { $0.removeFromSuperview() }
        var all = models
        if !overflow.isEmpty {
            all.append(PillModel(
                key: "overflow",
                text: "+\(overflow.count)",
                accessibilityText: "\(overflow.count) more windows",
                icon: nil,
                isActive: overflow.contains(where: \.isActive),
                action: {}
            ))
        }
        tabs = all.map { model in
            let tab: EdgeTabView
            if model.key == "overflow" {
                weak var box: EdgeTabView?
                let wired = PillModel(
                    key: model.key, text: model.text, accessibilityText: model.accessibilityText,
                    icon: nil, isActive: model.isActive,
                    action: { [weak self] in if let self, let box { self.showOverflowMenu(from: box) } }
                )
                tab = EdgeTabView(model: wired, edge: edge, isIconOnly: layout.isIconOnly, appearance: appearance)
                box = tab
            } else {
                tab = EdgeTabView(model: model, edge: edge, isIconOnly: layout.isIconOnly, appearance: appearance)
            }
            addSubview(tab)
            return tab
        }
        needsLayout = true
    }

    // MARK: Menus

    private func tab(at point: NSPoint) -> EdgeTabView? {
        tabs.first { $0.frame.contains(point) }
    }

    override func rightMouseDown(with event: NSEvent) {
        let window = tab(at: convert(event.locationInWindow, from: nil))?.model.window
        NSMenu.popUpContextMenu(tabMenu.contextMenu(for: window, includeQuit: false), with: event, for: self)
    }

    /// The "+N" tab: the windows that did not get a tab, as a menu beside the bar.
    private func showOverflowMenu(from anchor: EdgeTabView) {
        // The view is flipped: y grows downward. Open the menu on the inner side of the bar.
        let point: NSPoint
        switch edge {
        case .left: point = NSPoint(x: anchor.frame.maxX + 4, y: anchor.frame.minY)
        case .right: point = NSPoint(x: anchor.frame.minX - 4, y: anchor.frame.minY)
        case .bottom: point = NSPoint(x: anchor.frame.minX, y: anchor.frame.minY - 4)
        }
        tabMenu.overflowMenu(overflowModels).popUp(positioning: nil, at: point, in: self)
    }
}
