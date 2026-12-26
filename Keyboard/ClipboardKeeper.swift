import KeyboardCore
import KeyboardModel
import KeyboardViews
import UIKit

/// Keeps what is copied, once that is switched on in the app. iOS tells no keyboard about a copy: while ours is open it asks every
/// second whether the clipboard changed, which is only a number, and reads it when it did. Of what was copied while it was closed,
/// it finds the last.
///
/// Until "Paste from Other Apps" is allowed for the app in Settings, iOS asks the person before each reading. Nobody wants that
/// question while typing, so until then the clipboard is read only when somebody opens it.
final class ClipboardKeeper {
    private var copy = KeptFile<Clipboard>.Copy(Clipboard())
    private var choice = ClipboardChoice()
    /// Between coming and going.
    private var isThere = false
    /// The clipboard's changes when the keyboard came, or when a private field was last looked at.
    private var before = 0
    private var hasAccess = false
    private var isReading = false
    private var wasRefused = false
    private var timer: Timer?
    /// Whether the field is one from which nothing is kept, asked again each time.
    private var isPrivate: () -> Bool = { true }
    var changed: (Clips) -> Void = { _ in }

    private var clips: Clips {
        guard hasAccess else { return .needsAccess }
        guard choice.isOn else { return .isOff }
        return copy.value.items.isEmpty && wasRefused ? .refused : .items(copy.value.items)
    }

    /// The keyboard is there.
    func begin(_ choice: ClipboardChoice, hasAccess: Bool, isPrivate: @escaping () -> Bool) {
        end()
        (self.hasAccess, self.isPrivate, self.choice, isThere) = (hasAccess, isPrivate, choice, true)
        guard hasAccess else { return changed(clips) }
        let kept = Kept.clipboard.copy()
        guard choice.isOn else {
            // Switched off, nothing stays.
            if kept != nil { Kept.later { Kept.clipboard.delete() } }
            copy = .init(clears: choice.clears, Clipboard())
            return changed(clips)
        }
        before = UIPasteboard.general.changeCount
        if let kept, kept.clears >= choice.clears {
            copy = kept
            copy.value.expire(choice)
            if copy.value != kept.value { save() }
        } else {
            copy = .init(clears: choice.clears, Clipboard())
            // What was deleted in the app must not come back from the clipboard, where the last of it still is.
            if choice.clears > 0 {
                copy.value.seen = before
                save()
            }
        }
        changed(clips)
        watch()
    }

    /// Somebody opens the history.
    func open() { look(mayAsk: true) }

    func end() {
        if isThere, hasAccess, choice.isOn, isPrivate() { skipPrivate(UIPasteboard.general.changeCount) }
        isThere = false
        timer?.invalidate()
        timer = nil
    }

    /// What is copied while a private field is open came from it, and is never read. What was copied before is only left for later.
    private func skipPrivate(_ count: Int) {
        guard count != before else { return }
        (before, copy.value.seen) = (count, count)
        save()
    }

    private func watch() {
        guard isThere, hasAccess, choice.isOn, copy.value.isAllowed, timer == nil else { return }
        look(mayAsk: false)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look(mayAsk: false) } }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func look(mayAsk: Bool) {
        guard hasAccess, choice.isOn, mayAsk || copy.value.isAllowed, !isReading else { return }
        let board = UIPasteboard.general
        let count = board.changeCount
        guard count != copy.value.seen else { return }
        guard !isPrivate() else { return skipPrivate(count) }
        // Password managers may mark what they copy.
        guard !board.types.contains(where: { $0.localizedCaseInsensitiveContains("concealed") }) else {
            copy.value.seen = count
            return save()
        }
        isReading = true
        Self.read { [weak self] answer in
            guard let self else { return }
            isReading = false
            wasRefused = answer == .refused
            // Not seen then: once pasting is allowed, this one is still there.
            if wasRefused { copy.value.isAllowed = false } else { copy.value.seen = count }
            if case .text(let text, let took) = answer {
                // Nobody answers a question this fast.
                copy.value.isAllowed = took < 0.5
                copy.value.keep(text, choice: choice)
            }
            copy.value.expire(choice)
            save()
            changed(clips)
            if copy.value.isAllowed {
                watch()
            } else {
                timer?.invalidate()
                timer = nil
            }
        }
    }

    enum Answer: Equatable, Sendable {
        case text(String, took: Double)
        /// Nothing that is text.
        case nothing
        case refused
    }

    /// Reads what was copied last. iOS may ask first, and the keyboard goes on meanwhile.
    static func read(_ answer: @escaping @MainActor (Answer) -> Void) {
        let start = CACurrentMediaTime()
        // iOS answers on a thread of its own.
        let done: @Sendable (String?, (any Error)?) -> Void = { text, _ in
            let found = text.map { Answer.text($0, took: CACurrentMediaTime() - start) } ?? .refused
            Task { @MainActor in answer(found) }
        }
        let providers = UIPasteboard.general.itemProviders
        if let words = providers.first(where: { $0.canLoadObject(ofClass: String.self) }) {
            _ = words.loadObject(ofClass: String.self) { @Sendable in done($0, $1) }
        } else if let link = providers.first(where: { $0.canLoadObject(ofClass: URL.self) }) {
            _ = link.loadObject(ofClass: URL.self) { @Sendable in done($0?.absoluteString, $1) }
        } else {
            answer(.nothing)
        }
    }

    func setPinned(_ pinned: Bool, _ item: ClipboardHistory.Item) { change { $0.setPinned(pinned, item) } }
    func remove(_ item: ClipboardHistory.Item) { change { $0.remove(item) } }

    private func change(_ change: (inout Clipboard) -> Void) {
        change(&copy.value)
        save()
        changed(clips)
    }

    /// Not on the main thread, and never over what the app deleted meanwhile.
    private func save() {
        copy.saves += 1
        Kept.later { [weak self, mine = copy] in
            var mine = mine
            if let other = Kept.clipboard.copy() {
                guard other.clears <= mine.clears else { return }
                if !mine.obey(other).isEmpty { Task { @MainActor in self?.obey(other) } }
            }
            Kept.clipboard.write(mine)
        }
    }

    private func obey(_ other: KeptFile<Clipboard>.Copy) {
        copy.obey(other)
        changed(clips)
    }
}
