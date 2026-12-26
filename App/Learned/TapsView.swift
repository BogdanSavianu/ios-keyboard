import KeyboardCore
import KeyboardModel
import SwiftUI

/// Where the taps land, and where the borders between the keys went for it. One map for each way the phone was held.
struct TapsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var maps: [TapMap]?
    @State private var shown: String?
    @State private var chosen: Int?
    @State private var asks: Question?

    private enum Question { case one, all }

    var body: some View {
        List {
            if let map = maps?.first(where: { $0.signature == shown }) ?? maps?.first {
                Section {
                    TapPicture(map: map, chosen: $chosen)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                        .listRowBackground(Color.white)
                        .listRowSeparator(.hidden)
                    TapLegend()
                        .listRowBackground(Color.white)
                } header: {
                    if let maps, maps.count > 1 { TapMapPicker(maps: maps, shown: Binding { map.signature } set: { (shown, chosen) = ($0, nil) }) }
                } footer: {
                    Text("Tap a key to see its area. The keys you see never move.")
                }
                Section {
                    if let chosen, let name = name(of: chosen, on: map) {
                        LabeledContent("Room for \(name)", value: map.growth(of: chosen).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always())))
                    }
                    LabeledContent("Taps learned", value: map.learned, format: .number)
                    if map.hits.taps > 0 {
                        LabeledContent("Right key, as drawn", value: share(map.hits.drawn, of: map.hits.taps))
                        LabeledContent("Right key, with your borders", value: share(map.hits.learned, of: map.hits.taps))
                    }
                }
                Section {
                    Button("Forget these taps", role: .destructive) { asks = .one }
                        .confirmationDialog("Forget these taps?", isPresented: asking(.one), titleVisibility: .visible) {
                            Button("Forget", role: .destructive) { forget([map]) }
                        }
                    if let maps, maps.count > 1 {
                        Button("Forget all taps", role: .destructive) { asks = .all }
                            .confirmationDialog("Forget where you tap, however the phone was held?", isPresented: asking(.all), titleVisibility: .visible) {
                                Button("Forget", role: .destructive) { forget(maps) }
                            }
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

    private func asking(_ question: Question) -> Binding<Bool> {
        Binding { asks == question } set: { if !$0, asks == question { asks = nil } }
    }

    private func name(of place: Int, on map: TapMap) -> String? {
        let keys = map.grid.rows.joined().map(\.key)
        guard keys.indices.contains(place) else { return nil }
        return ColorTarget.title(of: Theme.name(of: keys[place]))
    }

    private func share(_ part: Int, of all: Int) -> String {
        (Double(part) / Double(all)).formatted(.percent.precision(.fractionLength(1)))
    }

    private func forget(_ maps: [TapMap]) {
        let left = Kept.memory.delete(maps.map { TypingMemory.taps($0.signature) }, after: model.settings.learningClears)
        chosen = nil
        Task { self.maps = await Self.maps(of: left, model.settings) }
    }

    @concurrent private static func maps(of memory: TypingMemory?, _ settings: KeyboardModel.Settings) async -> [TapMap] {
        memory.map { TapMap.all($0.touches, settings: settings, showsGlobe: Kept.health.read()?.showsGlobe ?? true) } ?? []
    }
}
