# 0008. Optional window tab bars on the left, right and bottom edges

Date: 2026-12-07. Status: accepted and implemented (2026-12-07). The owner chose the recommended options: hover reveal by default, and
skip an edge where an auto-hidden Dock reveals. Differences from the plan: the controller is `EdgeBarController`; the
context and +N menus are shared with the strip in `TabMenu.swift`; the bar slides inside a fixed panel instead of
moving the panel; edge bars do not reorder by dragging.

## Context
The strip draws one tab per window inside the menu bar (0004, 0006). The owner wants the same tabs along
the other screen edges: left, right and bottom. The bars must stay thin, must not get in the way of normal
work, and must be reachable by the pointer at the screen edge. The default menu bar behavior must not
change, so the edge bars are a setting that is off by default.

## Decision

### Visibility: hover reveal or always visible (owner to choose)
Recommended: **hover reveal**. Each enabled edge has a 2pt trigger line on the screen edge. When the pointer
rests in the trigger for 0.15s, the bar slides in. It hides 0.5s after the pointer leaves both the trigger
and the bar. Nothing is drawn while the pointer is away, so the bars do not cover window content.

Alternative: **always visible**. The bar is drawn at all times, 36pt wide on a side or 24pt tall at the bottom.
It is always reachable without a dwell, but it covers the outer part of windows and their controls at that edge.

The rest of this record works with either choice. Only the visibility state machine (Core) and the bar
window's show and hide calls (App) differ.

### Thin bars
- Side bars (left and right): a vertical column of icon-only tabs, 36pt wide. Each tab is 28pt tall and 4pt
  apart. Window names show as tooltips and in VoiceOver labels, as they already do for menu bar tabs.
- Bottom bar: one row of tabs, 24pt tall, with the usual label modes (same look as the menu bar strip).
- The number of tabs shown reuses the existing "Show up to N tabs" setting (3 to 12, default 8). The rest go in
  a **+N** tab that opens the same menu as the menu bar.
- Tab order reuses `TabOrderMode` from Settings. Automatic (stable first-seen order) is the default, so tabs
  do not move under the pointer. No new order mode is added.

### Dock and menu bar avoidance
- The top edge is the menu bar. Side bars start below `visibleFrame.maxY` and end above `visibleFrame.minY`.
- The bottom bar sits at `visibleFrame.minY`. A visible Dock on the bottom edge already reserves that space, so
  the bar sits above the Dock and does not cover its icons.
- A visible Dock on the left or right reserves space in `visibleFrame`, so the side bar sits beside it.
- **Dock auto-hide (default: skip the edge).** An auto-hidden Dock reserves no space, but its reveal happens at
  the same screen edge where a bar would sit. An edge bar on that edge would take the pointer that reveals the
  Dock. So an edge is skipped on a display when Dock auto-hide is on for that edge and the display shows no
  reserved inset there. `--list` prints the skip and the reason. The owner may prefer overlap instead.
- Dock position and auto-hide come from the `com.apple.dock` defaults (`orientation`, `autohide`), read only.
  Nothing is written to them and no macOS setting is changed.
- Corners: the bottom bar owns the two bottom corners. When the bottom bar is on, side bars end above it.

### Several displays
- Each display gets its own bars, using that display's own `NSScreen.frame` and `visibleFrame`. Coordinates
  are Cocoa, so no Accessibility conversion is needed.
- A window belongs to the display that holds its center (`WindowProvider.windows(on:)`), as tabs do now.
  Each bar shows only the windows of its display.
- The Displays setting (all displays, or per display toggle) applies to the edge bars too.
- Full screen stays per display: `FullScreenRule` decides whether a display's bars step aside.
- Dock auto-hide is read once, but it applies to whichever display holds the Dock. The per-display rule above
  therefore depends on the `visibleFrame` inset, which is measured on each display.

### Tab ordering
- Edge bars use the same order as the menu bar on the same display, so a window keeps the same position in
  both. Recency (Most recently used first) is one choice in Settings, not a separate mode.
- Fixed order (Automatic) is the default. It suits bars at the screen edge, because the pointer goes to the
  same spot for the same window.

### Setting (off by default)
- `mw.edgeBarEdges`: a set of `left`, `right`, `bottom`. Default: empty, so the edge bars are off and the menu
  bar behaves as it does today.
- `mw.edgeBarVisibility`: `hover` or `always`. Default: `hover`, pending the owner's choice above.
- Both keys get a `SettingID` case, a `Defaults` entry, and a reset arrow in Settings (Displays pane).
- The top menu bar strip stays on and unchanged. The edge bars are independent of it.

### Pure logic and tests (Core, with unit tests)
Core gets no AppKit. Each rule takes plain values and returns plain values.

| Core type (new file) | Decides | Test file |
| --- | --- | --- |
| `EdgeBarGeometry.swift` | Rect for each edge bar from screen frame, visible frame, enabled edges, thickness, and the bottom-owns-corners rule | `EdgeBarGeometryTests.swift` |
| `DockEdgeRule.swift` | Which edges are skipped: Dock auto-hide on an edge with no reserved inset | `DockEdgeRuleTests.swift` |
| `EdgeRevealState.swift` | Visible or hidden from pointer-in-trigger, pointer-in-bar and time, with the 0.15s and 0.5s delays | `EdgeRevealStateTests.swift` |
| `EdgeTabLayout.swift` | Tab length and offsets along the bar, the number shown, the +N count, and icon-only when the bar is crowded | `EdgeTabLayoutTests.swift` |
| `EdgeBarEdge.swift` | Parse the stored edge set; unknown values dropped; empty means off | `EdgeBarEdgeTests.swift` |

App layer (kept thin, calls Core):
- `EdgeBarPanel.swift`: borderless, non-activating `NSPanel`, `canBecomeKey` false, one per display and edge.
  Level and collection behavior copied from `StripPanel` (no `constrainFrameRect` override is needed here, since
  the bar stays inside `visibleFrame`).
- `EdgeBarView.swift`: draws the tabs with `PillView` and handles clicks through `WindowRaiser`, the same path as
  menu bar tabs.
- `EdgeBarController.swift` (name to confirm at implementation): a global `mouseMoved` monitor feeds
  `EdgeRevealState`. The monitor replaces polling, so idle CPU does not rise.
- `AppDelegate.swift`: builds the bars in `refresh()` next to the menu bar strips, using the same window list and
  full-screen frames.
- `SettingsView.swift` and `Settings.swift`: the two settings above.
- `ListCommand.swift`: prints each bar's frame, its skip reason, and its tabs.
- `DemoData.swift` and `DemoMode.swift`: demo mode may show the bars for screenshots, using invented windows only.

## Consequences
- Off by default, so existing users see no change until they turn an edge on.
- The hover mode needs a global mouse monitor. That reads pointer position only, but the owner should confirm that
  macOS does not ask for another permission. Accessibility is expected to be enough. Verify on the Mac.
- A bar on an edge with a fixed window control (for example a sidebar's scroll bar) can cover it when the bar is always
  visible. Hover mode avoids that.
- Full-screen windows and the menu bar strip rules carry over unchanged. Only the screen that holds a full-screen window
  loses its bars.
- Dock behavior with several displays and auto-hide cannot be proven by unit tests. Test it by hand on a two-display Mac
  with the Dock on each edge, with auto-hide on and off, before release.
- Scope: the feature adds about 5 Core files, 5 test files and 5 App files. Each new top-level folder would need owner
  review under `.ai/structure.txt`. None is planned.
- No dependency, no network, no new permission prompt (to be verified; see above).
- Code: `Sources/MenubarWindowsCore/Edge*.swift`, `Sources/MenubarWindowsCore/DockEdgeRule.swift`,
  `Sources/MenubarWindows/EdgeBar*.swift`, `Tests/MenubarWindowsCoreTests/Edge*Tests.swift`.
