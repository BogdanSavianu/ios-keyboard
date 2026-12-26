import KeyboardCore
import KeyboardModel
import SwiftUI

/// Every word the keyboard learned, which can be deleted one by one or all at once.
struct WordsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var memory: TypingMemory?
    @State private var search = ""
    @State private var asks = false

    private struct Word: Identifiable {
        var id: String
        var spelling: String
        var count: Int
        var isKept: Bool
    }

    var body: some View {
        let words = words
        List {
            Group {
                let unwanted = unwanted
                if !unwanted.isEmpty {
                    Section {
                        ForEach(unwanted, id: \.self) { word in Text(word) }
                            .onDelete { places in forget(places.map { TypingMemory.refusal(of: unwanted[$0]) }) }
                    } header: {
                        Text("Never suggested")
                    } footer: {
                        Text("Delete a word here to see it suggested again.")
                    }
                }
                let kept = words.filter(\.isKept)
                if !kept.isEmpty {
                    Section("Never corrected") { rows(kept) }
                }
                let fixes = fixes
                if !fixes.isEmpty {
                    Section("Fixed by you") {
                        ForEach(fixes, id: \.typed) { fix in Text("\(fix.typed) → \(fix.word)") }
                            .onDelete { places in
                                forget(places.map { TypingMemory.fixes(of: fixes[$0].typed) })
                            }
                    }
                }
                let refused = refused
                if !refused.isEmpty {
                    Section("Taken back by you") {
                        ForEach(refused, id: \.typed) { refusal in Text("\(refusal.typed), not \(refusal.word)") }
                            .onDelete { places in
                                forget(places.map { TypingMemory.fixes(of: refused[$0].typed) })
                            }
                    }
                }
                let typed = words.filter { !$0.isKept }
                if !typed.isEmpty {
                    Section("Typed") { rows(typed) }
                }
            }
            .stageRow()
        }
        .onStage()
        .overlay {
            if words.isEmpty, fixes.isEmpty, refused.isEmpty, unwanted.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView(
                        "Nothing to show", systemImage: "character.book.closed",
                        description: Text("The words appear here when the keyboard has Full Access. It learns without it too."))
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .searchable(text: $search)
        .textInputAutocapitalization(.never)
        // What is looked for here is not learned again.
        .autocorrectionDisabled()
        .navigationTitle("Words")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Forget all", systemImage: "trash", role: .destructive) { asks = true }
                .disabled(memory == nil)
                .confirmationDialog("Forget all words?", isPresented: $asks, titleVisibility: .visible) {
                    Button("Forget all", role: .destructive) { forget([TypingMemory.words]) }
                }
        }
        .task { memory = Kept.memory.read(after: model.settings.learningClears) }
    }

    private var words: [Word] {
        guard let memory else { return [] }
        return memory.learnedWords.compactMap { word in
            let spelling = word.spellings.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? word.key
            guard search.isEmpty || spelling.localizedStandardContains(search) else { return nil }
            return Word(id: word.key, spelling: spelling, count: word.spellings.values.reduce(0, +), isKept: word.kept)
        }
        .sorted { ($1.count, $0.id) < ($0.count, $1.id) }
    }

    private var fixes: [(typed: String, word: String)] { taught { $0.max { $0.value < $1.value }.flatMap { $0.value > 0 ? $0.key : nil } } }

    private var refused: [(typed: String, word: String)] {
        taught { words in
            let refused = words.filter { $0.value < 0 }.keys.sorted()
            return refused.isEmpty ? nil : refused.joined(separator: ", ")
        }
    }

    private var unwanted: [String] { (memory?.unwanted ?? []).filter { search.isEmpty || $0.localizedStandardContains(search) }.sorted() }

    private func taught(_ word: ([String: Int]) -> String?) -> [(typed: String, word: String)] {
        (memory?.fixes ?? [:]).compactMap { typed, words in
            guard let word = word(words), search.isEmpty || typed.localizedStandardContains(search) || word.localizedStandardContains(search)
            else { return nil }
            return (typed, word)
        }
        .sorted { $0.typed < $1.typed }
    }

    private func forget(_ parts: [String]) { memory = Kept.memory.delete(parts, after: model.settings.learningClears) }

    private func rows(_ words: [Word]) -> some View {
        ForEach(words) { word in
            LabeledContent(word.spelling) { if word.count > 0 { Text(word.count, format: .number) } }
        }
        .onDelete { places in
            forget(places.map { TypingMemory.word(words[$0].id) })
        }
    }
}
