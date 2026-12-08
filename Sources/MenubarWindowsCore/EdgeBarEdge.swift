// EdgeBarEdge.swift
// The three screen edges that can carry a window tab bar (the top edge is the menu bar strip), and the
// stored form of the chosen set. Pure, so parsing is unit tested.
//
// Gotchas:
// - The stored value is a list of raw strings. Unknown names and repeats are dropped and the result is
//   always in the fixed order left, right, bottom, so a hand-edited or newer value never breaks launch.
// - An empty set means the edge bars are off. That is the default.

public enum EdgeBarEdge: String, CaseIterable, Sendable {
    case left
    case right
    case bottom

    public var isSide: Bool { self != .bottom }

    /// The name shown in Settings.
    public var title: String {
        switch self {
        case .left: return "Left edge"
        case .right: return "Right edge"
        case .bottom: return "Bottom edge"
        }
    }

    /// The edges named in `raw`, deduplicated, in the fixed order. Unknown names are ignored.
    public static func parse(_ raw: [String]) -> [EdgeBarEdge] {
        let wanted = Set(raw.map { $0.lowercased() })
        return allCases.filter { wanted.contains($0.rawValue) }
    }

    /// The stored form of `edges`: raw names in the fixed order, no repeats.
    public static func serialize(_ edges: [EdgeBarEdge]) -> [String] {
        allCases.filter { edges.contains($0) }.map(\.rawValue)
    }
}
