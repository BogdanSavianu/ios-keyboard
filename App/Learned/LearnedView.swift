import KeyboardCore
import KeyboardModel
import SwiftUI

/// Everything the keyboard knows about somebody, and one button to forget it.
struct LearnedView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    /// nil until it was read.
    @State private var learned: Learned?
    @State private var map: TapMap?
    @State private var asks = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { TapsView() } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Where you tap").font(.headline)
                            if let map {
                                TapPicture(map: map, chosen: .constant(nil))
                                    // A tap on it opens the page.
                                    .allowsHitTesting(false)
                                    .padding(10)
                                    .background(.white, in: .rect(cornerRadius: 14))
                            } else if learned == nil || learned?.place != nil {
                                RoundedRectangle(cornerRadius: 14).fill(.fill.tertiary).frame(height: 160)
                            } else {
                                Text("Your taps appear here when the keyboard has Full Access.").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    NavigationLink { WordsView() } label: { LabeledContent("Words") { if let learned { Text(learned.words, format: .number) } } }
                    NavigationLink { LogView() } label: {
                        LabeledContent("Correction log") {
                            if !model.settings.keepsLog { Text("Off") } else if let learned { Text(learned.corrections, format: .number) }
                        }
                    }
                    NavigationLink("Keyboard health") { HealthView() }
                    RecentEmojiButton()
                }
                Section {
                    Button("Forget everything", role: .destructive) { asks = true }
                        .frame(maxWidth: .infinity)
                        .confirmationDialog("Forget everything?", isPresented: $asks, titleVisibility: .visible) {
                            Button("Forget everything", role: .destructive, action: forget)
                        } message: {
                            Text("Words, taps, corrections, recent emoji and the clipboard history.")
                        }
                }
            }
            .navigationTitle("Learned")
            .navigationBarTitleDisplayMode(.inline)
            // Also after something was forgotten on one of the pages.
            .onAppear(perform: read)
            .onChange(of: phase) { _, phase in if phase == .active { read() } }
            // The map takes a moment, the rest doesn't wait for it.
            .task(id: learned) { map = await learned?.map() }
        }
    }

    private func read() {
        Task { learned = await Learned.read(model.settings, isDark: scheme == .dark) }
    }

    private func forget() {
        model.forgetEverything()
        (learned, map) = (Learned(), nil)
    }
}

/// What the page shows of it.
nonisolated private struct Learned: Equatable, Sendable {
    /// Where most was typed, and the taps.
    var place: TapMap.Place?
    var touches = TouchModel()
    /// The map depends on them too: on the keys of the rows, and on the space the look has around its keys.
    var settings = KeyboardModel.Settings()
    var isDark = true
    var words = 0
    var corrections = 0

    @concurrent static func read(_ settings: KeyboardModel.Settings, isDark: Bool) async -> Learned {
        let memory = Kept.memory.read(after: settings.learningClears)
        return Learned(
            place: memory.flatMap { TapMap.places($0.touches).first }, touches: memory?.touches ?? TouchModel(), settings: settings, isDark: isDark, words: memory?.learnedWords.count ?? 0,
            corrections: settings.keepsLog ? Kept.log.read(after: settings.logClears)?.corrected ?? 0 : 0)
    }

    @concurrent func map() async -> TapMap? {
        place.flatMap {
            TapMap(touches, at: $0, settings: settings, spacing: settings.style(dark: isDark).spacing, showsGlobe: Kept.health.read()?.showsGlobe ?? true)
        }
    }
}
