import SwiftUI

/// Keys beside and under each other. Those of a row are equally high, and a last row that isn't full is spread out.
struct KeyGrid: Layout {
    var columns: Int
    var gap = 7.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : 340 } ?? 340
        let rows = rows(subviews)
        let high = rows.reduce(0) { $0 + height($1, width) }
        return CGSize(width: width, height: high + gap * Double(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var top = bounds.minY
        for row in rows(subviews) {
            let (wide, high) = (width(of: row, bounds.width), height(row, bounds.width))
            for (place, view) in row.enumerated() {
                view.place(at: CGPoint(x: bounds.minX + Double(place) * (wide + gap), y: top), proposal: ProposedViewSize(width: wide, height: high))
            }
            top += high + gap
        }
    }

    private func rows(_ views: Subviews) -> [[LayoutSubview]] {
        var rows: [[LayoutSubview]] = [], isFull = true
        for view in views {
            let isWhole = view[WholeRow.self]
            if isFull || isWhole || rows[rows.count - 1].count == columns { rows.append([view]) } else { rows[rows.count - 1].append(view) }
            isFull = isWhole
        }
        return rows
    }

    private func width(of row: [LayoutSubview], _ width: Double) -> Double { max((width - gap * Double(row.count - 1)) / Double(row.count), 0) }

    private func height(_ row: [LayoutSubview], _ width: Double) -> Double {
        let wide = self.width(of: row, width)
        return row.map { $0.sizeThatFits(ProposedViewSize(width: wide, height: nil)).height }.max() ?? 0
    }
}

nonisolated private struct WholeRow: LayoutValueKey { static let defaultValue = false }

extension View {
    /// A row of its own in a `KeyGrid`.
    func wholeRow() -> some View { layoutValue(key: WholeRow.self, value: true) }
}
