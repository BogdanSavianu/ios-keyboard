import KeyboardCore
import KeyboardModel
import SwiftUI

/// Where the taps land, and where the borders between the keys went for it. One map for each way the phone was held.
struct TapsView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var places: [TapMap.Place]?
    @State private var touches = TouchModel()
    /// The one that is looked at. It is drawn when it is chosen.
    @State private var shown: TapMap.Place?
    @State private var map: TapMap?
    @State private var chosen: Int?
    @State private var asks: Question?

    private enum Question { case one, all }

    var body: some View {
        KeyboardPage { _ in
            if let map, let places {
                VStack(spacing: 12) {
                    if places.count > 1 { TapMapPicker(places: places, shown: $shown) }
                    VStack(spacing: 12) {
                        TapPicture(map: map, chosen: $chosen, isChoosable: true)
                        TapLegend()
                    }
                    .padding(12)
                    .background(.white, in: .rect(cornerRadius: 22))
                    Text("Tap a key to see its area. The keys you see never move.")
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                        .textCase(nil)
                }
            }
        } settings: { keyboard in
            Panels {
                if let map, let places {
                    keyboard.keyboard
                    Plate(columns: 1) {
                        Display {
                            if let chosen, let name = name(of: chosen, on: map) {
                                LabeledContent("Room for \(name)", value: map.growth(of: chosen).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always())))
                            }
                            LabeledContent("Taps learned", value: map.learned, format: .number)
                            if map.hits.taps > 0 {
                                LabeledContent("Right key, as drawn", value: share(map.hits.drawn, of: map.hits.taps))
                                LabeledContent("Right key, with your borders", value: share(map.hits.learned, of: map.hits.taps))
                            }
                        }
                    }
                    Plate {
                        KeyButton(title: "Forget these taps", symbol: "trash", isDestructive: true) { asks = .one }
                            .confirmationDialog("Forget these taps?", isPresented: asking(.one), titleVisibility: .visible) {
                                Button("Forget", role: .destructive) { forget([map.place]) }
                            }
                        if places.count > 1 {
                            KeyButton(title: "Forget all taps", symbol: "trash", isDestructive: true) { asks = .all }
                                .confirmationDialog("Forget where you tap, however the phone was held?", isPresented: asking(.all), titleVisibility: .visible) {
                                    Button("Forget", role: .destructive) { forget(places) }
                                }
                        }
                    }
                }
            }
        }
        .overlay {
            if places?.isEmpty == true {
                ContentUnavailableView(
                    "Nothing to show", systemImage: "hand.tap",
                    description: Text("Your taps appear here when the keyboard has Full Access. It learns without it too."))
            }
        }
        .onStage()
        .navigationTitle("Where you tap")
        .navigationBarTitleDisplayMode(.inline)
        .task { show(Kept.memory.read(after: model.settings.learningClears)) }
        .task(id: shown) {
            chosen = nil
            map = await Self.map(of: touches, at: shown, model.settings, isDark: scheme == .dark)
        }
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

    private func forget(_ places: [TapMap.Place]) {
        show(Kept.memory.delete(places.map { TypingMemory.taps($0.id) }, after: model.settings.learningClears))
    }

    private func show(_ memory: TypingMemory?) {
        touches = memory?.touches ?? TouchModel()
        let places = TapMap.places(touches)
        (self.places, shown) = (places, places.first)
    }

    @concurrent private static func map(of touches: TouchModel, at place: TapMap.Place?, _ settings: KeyboardModel.Settings, isDark: Bool) async -> TapMap? {
        place.flatMap {
            TapMap(touches, at: $0, settings: settings, spacing: settings.style(dark: isDark).room, showsGlobe: Kept.health.read()?.showsGlobe ?? true)
        }
    }
}
