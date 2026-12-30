import SwiftUI

/// Dibaw's four tiles, used as the clock: each quarter of a session fills one tile.
struct Tiles: View {
    var progress: Double
    var size: CGFloat
    var empty = Theme.emptyTile
    private let colors = [Theme.lime, Theme.green, Theme.green, Theme.lime]

    var body: some View {
        let gap = size * 0.13, side = (size - gap) / 2
        VStack(spacing: gap) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<2, id: \.self) { col in tile(row * 2 + col, side) }
                }
            }
        }
        .frame(width: size, height: size)
    }

    private func tile(_ i: Int, _ side: CGFloat) -> some View {
        let fill = min(1, max(0, progress * 4 - Double(i)))
        let shape = RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
        return shape.fill(empty)
            .overlay(alignment: .bottom) { Rectangle().fill(colors[i]).frame(height: side * fill) }
            .clipShape(shape)
            .frame(width: side, height: side)
    }
}
