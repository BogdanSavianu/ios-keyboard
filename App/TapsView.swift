import KeyboardCore
import KeyboardModel
import SwiftUI

/// Where the taps land, and where the borders between the keys went for it. One map for each way the phone was held.
struct TapsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var maps: [TapMap]?
    @State private var shown: String?
    @State private var asks = false

    var body: some View {
        List {
            if let map = maps?.first(where: { $0.signature == shown }) ?? maps?.first {
                Section {
                    TapPicture(map: map)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                        .listRowBackground(Color.white)
                } header: {
                    if let maps, maps.count > 1 {
                        Group {
                            if maps.count > 3 { picker(maps, map).pickerStyle(.menu) } else { picker(maps, map).pickerStyle(.segmented) }
                        }
                        .textCase(nil)
                        .padding(.bottom, 8)
                    }
                } footer: {
                    Text("The lines are where one key ends and the next begins. The keys you see never move.")
                }
                Section {
                    LabeledContent("Taps learned", value: map.learned, format: .number)
                    if map.hits.taps > 0 {
                        LabeledContent("Right key, as drawn", value: share(map.hits.drawn, of: map.hits.taps))
                        LabeledContent("Right key, with your borders", value: share(map.hits.learned, of: map.hits.taps))
                    }
                }
                Section {
                    Button("Forget these taps", role: .destructive) { asks = true }
                        .confirmationDialog("Forget where you tap?", isPresented: $asks, titleVisibility: .visible) {
                            Button("Forget", role: .destructive) { forget(map) }
                        }
                }
            }
        }
        .overlay {
            if maps?.isEmpty == true {
                ContentUnavailableView(
                    "Nothing to show", systemImage: "hand.tap",
                    description: Text("Your taps appear here when the keyboard has Full Access. It learns without it too."))
            }
        }
        .navigationTitle("Where you tap")
        .navigationBarTitleDisplayMode(.inline)
        .task { maps = await Self.maps(of: Kept.memory.read(after: model.settings.learningClears), model.settings) }
    }

    private func picker(_ maps: [TapMap], _ map: TapMap) -> some View {
        Picker("Phone", selection: Binding { map.signature } set: { shown = $0 }) {
            ForEach(maps, id: \.signature) { Text($0.title).tag($0.signature) }
        }
    }

    private func share(_ part: Int, of all: Int) -> String {
        (Double(part) / Double(all)).formatted(.percent.precision(.fractionLength(1)))
    }

    private func forget(_ map: TapMap) {
        let left = Kept.memory.delete([TypingMemory.taps(map.signature)], after: model.settings.learningClears)
        Task { maps = await Self.maps(of: left, model.settings) }
    }

    @concurrent private static func maps(of memory: TypingMemory?, _ settings: KeyboardModel.Settings) async -> [TapMap] {
        memory.map { TapMap.all($0.touches, settings: settings, showsGlobe: Kept.health.read()?.showsGlobe ?? true) } ?? []
    }
}

/// An empty white keyboard, with the taps and the borders over it.
struct TapPicture: View {
    let map: TapMap
    @State private var heat: CGImage?

    private static let ink = Color(white: 0.12)

    var body: some View {
        Canvas { context, size in
            let scale = size.width / map.grid.width
            context.scaleBy(x: scale, y: scale)
            let keys = map.grid.rows.joined().map { (key: $0.key, frame: CGRect(x: $0.frame.x, y: $0.frame.y, width: $0.frame.width, height: $0.frame.height)) }
            for item in keys {
                let shape = Path(roundedRect: item.frame, cornerRadius: map.metrics.cornerRadius, style: .continuous)
                context.fill(shape, with: .color(Color(white: 0.965)))
                context.stroke(shape, with: .color(Color(white: 0.88)), lineWidth: 1)
            }
            let area = CGRect(x: 0, y: 0, width: map.grid.width, height: map.metrics.keysHeight)
            if let heat { context.draw(Image(decorative: heat, scale: 1).interpolation(.high), in: area) }
            for item in keys {
                guard let label = item.key.label, label != " " else { continue }
                context.draw(
                    Text(label.uppercased()).font(.system(size: map.metrics.letterSize * 0.7)).foregroundStyle(Color(white: 0.45)),
                    at: CGPoint(x: item.frame.midX, y: item.frame.midY))
            }
            var lines = Path()
            for (from, to) in map.borders {
                lines.move(to: CGPoint(x: from.x, y: from.y))
                lines.addLine(to: CGPoint(x: to.x, y: to.y))
            }
            context.stroke(lines, with: .color(Self.ink), style: StrokeStyle(lineWidth: 1.2 / scale, lineCap: .round))
        }
        .aspectRatio(map.grid.width / map.metrics.keysHeight, contentMode: .fit)
        .task(id: map.signature) { heat = await Self.draw(map) }
        .accessibilityElement()
        .accessibilityLabel("Map of your taps")
    }

    /// One color, from nothing where no tap landed to dark where most did.
    @concurrent private static func draw(_ map: TapMap) async -> CGImage? {
        let heat = map.heat()
        var pixels = [UInt8]()
        pixels.reserveCapacity(heat.values.count * 4)
        for value in heat.values {
            // A few taps should show too.
            let amount = value.squareRoot()
            let alpha = min(amount * 1.4, 1) * 0.92
            let (red, green, blue) = (1 - 0.18 * amount * amount, 0.72 - 0.62 * amount, 0.42 - 0.34 * amount)
            for part in [red * alpha, green * alpha, blue * alpha, alpha] { pixels.append(UInt8(max(0, min(part, 1)) * 255)) }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: heat.columns, height: heat.rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: heat.columns * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

private extension TapMap {
    var title: String {
        let phone =
            switch posture {
            case .folded: "Folded"
            case .foldedTurned: "Turned"
            case .open: "Open"
            case .openTurned: "Open turned"
            }
        let parts = [isSplit ? "split" : nil, rows.contains(.tools) ? "action keys" : nil, rows.contains(.numbers) ? "number row" : nil]
        return ([phone] + parts.compactMap(\.self)).joined(separator: ", ")
    }
}
