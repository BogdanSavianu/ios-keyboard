import KeyboardCore
import KeyboardModel
import SwiftUI

/// An empty white keyboard: its keys, the taps, the borders between them, and where a border runs over a key.
struct TapPicture: View {
    let map: TapMap
    /// The key whose area is shown.
    @Binding var chosen: Int?
    /// Whether a tap on a key chooses it. Otherwise all of it is one picture.
    var isChoosable = false
    @State private var pictures = Pictures()

    static let heat = Color(red: 0.95, green: 0.42, blue: 0.24)
    static let key = Color(white: 0.62)
    static let border = Color(white: 0.1)
    static let overlap = Color(red: 0.16, green: 0.44, blue: 0.98)

    private struct Pictures {
        var heat: CGImage?
        var overlap: CGImage?
        var area: CGImage?
    }

    private var keys: [(label: String?, frame: CGRect)] {
        map.grid.rows.joined().map { ($0.key.label, CGRect(x: $0.frame.x, y: $0.frame.y, width: $0.frame.width, height: $0.frame.height)) }
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / map.grid.width
            context.scaleBy(x: scale, y: scale)
            let area = CGRect(x: 0, y: 0, width: map.grid.width, height: map.metrics.keysHeight)
            func outline(_ frame: CGRect) -> Path { Path(roundedRect: frame, cornerRadius: map.metrics.cornerRadius, style: .continuous) }
            for item in keys { context.fill(outline(item.frame), with: .color(Color(white: 0.965))) }
            if let picture = pictures.area { context.draw(Image(decorative: picture, scale: 1).interpolation(.high), in: area) }
            if let picture = pictures.heat { context.draw(Image(decorative: picture, scale: 1).interpolation(.high), in: area) }
            if let picture = pictures.overlap {
                var onKeys = context
                onKeys.clip(to: keys.reduce(into: Path()) { $0.addPath(outline($1.frame)) })
                onKeys.draw(Image(decorative: picture, scale: 1).interpolation(.high), in: area)
            }
            for (place, item) in keys.enumerated() {
                context.stroke(outline(item.frame), with: .color(Self.key), lineWidth: (place == chosen ? 2.2 : 1.2) / scale)
                guard let label = item.label, label != " " else { continue }
                context.draw(
                    Text(label.uppercased()).font(.system(size: map.metrics.letterSize * 0.7)).foregroundStyle(Color(white: 0.4)),
                    at: CGPoint(x: item.frame.midX, y: item.frame.midY))
            }
            var lines = Path()
            for (from, to) in map.borders {
                lines.move(to: CGPoint(x: from.x, y: from.y))
                lines.addLine(to: CGPoint(x: to.x, y: to.y))
            }
            context.stroke(lines, with: .color(Self.border), style: StrokeStyle(lineWidth: 1.4 / scale, lineCap: .round))
        }
        .aspectRatio(map.grid.width / map.metrics.keysHeight, contentMode: .fit)
        .overlay {
            if isChoosable {
                GeometryReader { proxy in
                    Color.clear.contentShape(.rect).onTapGesture { choose($0, width: proxy.size.width) }
                }
            }
        }
        .task(id: Shown(map)) {
            let drawn = await Self.draw(map)
            (pictures.heat, pictures.overlap) = drawn
        }
        .task(id: Shown(map, chosen)) { pictures.area = await Self.area(of: chosen, on: map) }
        .accessibilityElement(children: isChoosable ? .contain : .ignore)
        .accessibilityLabel("Map of your taps")
        .accessibilityChildren { if isChoosable { spokenKeys } }
    }

    /// What the pictures were drawn for: with more taps, or other margins, they have to be drawn anew.
    private struct Shown: Hashable {
        var place: TapMap.Place
        var metrics: Metrics
        var chosen: Int?

        init(_ map: TapMap, _ chosen: Int? = nil) { (place, metrics, self.chosen) = (map.place, map.metrics, chosen) }
    }

    /// The keys one by one, for VoiceOver.
    private var spokenKeys: some View {
        let keys = Array(map.grid.rows.joined().map(\.key).enumerated())
        return VStack {
            ForEach(map.grid.rows.indices, id: \.self) { row in
                let first = map.grid.rows[..<row].reduce(0) { $0 + $1.count }
                HStack {
                    ForEach(keys[first..<first + map.grid.rows[row].count], id: \.offset) { place, key in
                        Button(ColorTarget.title(of: Theme.name(of: key))) { chosen = chosen == place ? nil : place }
                            .accessibilityAddTraits(chosen == place ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func choose(_ at: CGPoint, width: Double) {
        guard width > 0 else { return }
        let scale = map.grid.width / width
        let (column, row) = (Int(at.x * scale / map.areas.step), Int(at.y * scale / map.areas.step))
        guard (0..<map.areas.columns).contains(column), (0..<map.areas.rows).contains(row) else { return }
        let key = map.areas.owners[row * map.areas.columns + column]
        chosen = key < 0 || key == chosen ? nil : key
    }

    /// One color for the taps, from nothing where none landed to dark where most did, and another where a neighbor reaches over a key.
    @concurrent private static func draw(_ map: TapMap) async -> (CGImage?, CGImage?) {
        let heat = map.heat()
        let taps = picture(columns: heat.columns, rows: heat.rows) { place in
            // A few taps should show too.
            let amount = heat.values[place].squareRoot()
            return (1 - 0.18 * amount * amount, 0.72 - 0.62 * amount, 0.42 - 0.34 * amount, min(amount * 1.4, 1) * 0.8)
        }
        let overlaps = map.overlaps
        return (taps, picture(columns: map.areas.columns, rows: map.areas.rows) { overlaps[$0] ? (0.16, 0.44, 0.98, 0.6) : (0, 0, 0, 0) })
    }

    @concurrent private static func area(of key: Int?, on map: TapMap) async -> CGImage? {
        guard let key else { return nil }
        return picture(columns: map.areas.columns, rows: map.areas.rows) { map.areas.owners[$0] == key ? (0.16, 0.44, 0.98, 0.2) : (0, 0, 0, 0) }
    }

    nonisolated private static func picture(columns: Int, rows: Int, _ color: (Int) -> (red: Double, green: Double, blue: Double, alpha: Double)) -> CGImage? {
        var pixels = [UInt8]()
        pixels.reserveCapacity(columns * rows * 4)
        for place in 0..<columns * rows {
            let color = color(place)
            for part in [color.red * color.alpha, color.green * color.alpha, color.blue * color.alpha, color.alpha] { pixels.append(UInt8(max(0, min(part, 1)) * 255)) }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
