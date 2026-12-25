import KeyboardCore
import KeyboardModel
import KeyboardWords
import Foundation
import Synchronization

/// The words, and what was learned from typing them. One for the whole process: iOS makes a new controller for every field, and
/// reading everything again each time would be slow.
final class Learning {
    static let shared = Learning()

    private(set) var corrector: Corrector?
    private var isLoading = false
    private var waiting: [() -> Void] = []
    /// The file as it was when we last read or saved it, without what was learned: that is in the corrector.
    private var last = KeptFile<TypingMemory>.Copy(TypingMemory())
    /// How often the app has asked to forget everything.
    private var clears = 0
    private let file = Known()
    private var names: [String] = []
    private var replacements: [(shortcut: String, phrase: String)] = []

    /// The saved file as it was when we last read or wrote it. Used where files are written, one after another.
    private nonisolated final class Known: Sendable {
        private let date = Mutex<Date?>(nil)

        func saved() { date.withLock { $0 = Kept.memory.written } }

        /// What is there now, if somebody else has written since.
        func changed() -> KeptFile<TypingMemory>.Copy? {
            guard let now = Kept.memory.written, now != date.withLock({ $0 }), let copy = Kept.memory.copy() else { return nil }
            date.withLock { $0 = now }
            return copy
        }
    }

    /// Reads the words the first time, and what was learned whenever the app or another keyboard of ours changed it. The keys do
    /// not wait for it.
    func ready(_ then: @escaping () -> Void) {
        if corrector != nil {
            then()
            return refresh()
        }
        waiting.append(then)
        guard !isLoading else { return }
        isLoading = true
        Task.detached(priority: .userInitiated) { [file] in
            let (lists, copy) = (WordLists(), file.changed())
            // Read in place from the file, so its weights don't count against the keyboard's memory.
            let sentence = Bundle.main.url(forResource: "sentence", withExtension: "model").flatMap(SentenceModel.init(url:))
            await MainActor.run { self.loaded(lists, copy, sentence) }
        }
    }

    private func loaded(_ lists: WordLists, _ copy: KeptFile<TypingMemory>.Copy?, _ sentence: SentenceModel?) {
        let corrector = lists.corrector()
        corrector.sentence = sentence
        corrector.setNames(names)
        corrector.setReplacements(replacements)
        self.corrector = corrector
        if let copy { use(copy) } else { last.clears = clears }
        for then in waiting { then() }
        waiting = []
    }

    /// Takes over what another keyboard of ours learned, or deletes what the app deleted.
    private func use(_ copy: KeptFile<TypingMemory>.Copy) {
        guard copy.clears >= clears else { return forget() }
        if copy.isNewer(than: last) { return adopt(copy) }
        let deleted = last.obey(copy)
        if !deleted.isEmpty { corrector?.changeMemory { memory in for part in deleted { memory.forget(part) } } }
    }

    private func adopt(_ copy: KeptFile<TypingMemory>.Copy) {
        corrector?.changeMemory { $0 = copy.value }
        last = copy
        last.value = TypingMemory()
    }

    private func refresh() {
        Task.detached(priority: .userInitiated) { [file] in
            guard let copy = file.changed() else { return }
            await MainActor.run { self.use(copy) }
        }
    }

    func save(last isLast: Bool) {
        if isLast, corrector?.memory.isFull == true { corrector?.changeMemory { $0.makeRoom() } }
        guard let memory = corrector?.memory else { return }
        var mine = last
        mine.value = memory
        last.saves += 1
        Kept.later(last: isLast) { [file, mine] in
            var copy = mine
            if let other = file.changed(), other.clears >= copy.clears {
                // Another keyboard of ours has saved more since: that counts.
                if other.isNewer(than: copy) {
                    Task { @MainActor in self.adopt(other) }
                    return
                }
                Task { @MainActor in self.use(other) }
                copy.obey(other)
            }
            Kept.memory.write(copy)
            file.saved()
        }
    }

    /// The app asks to forget everything by counting up.
    func obey(_ settings: Settings) {
        clears = max(clears, settings.learningClears)
        if corrector != nil, last.clears < clears { forget() }
    }

    private func forget() {
        corrector?.changeMemory { $0 = TypingMemory() }
        last.clears = clears
        save(last: false)
    }

    /// Names from the contacts and the text replacements of iOS. They are asked for each time and never saved.
    func use(_ entries: [(typed: String, text: String)]) {
        names = []
        replacements = []
        for (typed, text) in entries {
            if typed.lowercased() == text.lowercased() { names.append(text) } else { replacements.append((typed, text)) }
        }
        corrector?.setNames(names)
        corrector?.setReplacements(replacements)
    }
}
