import KeyboardCore
import KeyboardModel
import SwiftUI

/// Everything the keyboard knows about somebody, and one button to forget it.
struct LearnedView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var learned = Learned()
    @State private var asks = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { TapsView() } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Where you tap").font(.headline)
                            if let map = learned.map {
                                TapPicture(map: map, chosen: .constant(nil))
                                    // A tap on it opens the page.
                                    .allowsHitTesting(false)
                                    .padding(10)
                                    .background(.white, in: .rect(cornerRadius: 14))
                            } else {
                                Text("Your taps appear here when the keyboard has Full Access.").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    NavigationLink { WordsView() } label: { LabeledContent("Words", value: learned.words, format: .number) }
                    NavigationLink { LogView() } label: {
                        LabeledContent("Correction log") {
                            if model.settings.keepsLog { Text(learned.corrections, format: .number) } else { Text("Off") }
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
        }
    }

    private func read() {
        Task { learned = await Learned.read(model.settings) }
    }

    private func forget() {
        model.forgetEverything()
        learned = Learned()
    }
}

/// What the page shows of it.
nonisolated private struct Learned: Sendable {
    var map: TapMap?
    var words = 0
    var corrections = 0

    @concurrent static func read(_ settings: KeyboardModel.Settings) async -> Learned {
        let memory = Kept.memory.read(after: settings.learningClears)
        let maps = memory.map { TapMap.all($0.touches, settings: settings, showsGlobe: Kept.health.read()?.showsGlobe ?? true) }
        return Learned(
            map: maps?.first, words: memory?.learnedWords.count ?? 0,
            corrections: settings.keepsLog ? Kept.log.read(after: settings.logClears)?.corrected ?? 0 : 0)
    }
}
