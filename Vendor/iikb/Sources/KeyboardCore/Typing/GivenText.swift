/// Ours: which parts of the text came whole, from a shortcut or the clipboard, and were not typed letter by letter. It may be an
/// address or a number, so nothing of it is ever learned, logged or corrected, however much is typed after it, and also not when
/// somebody goes back into it.
///
/// Places are counted from the caret, because the start of the text is wherever the app cuts what it shows.
public struct GivenText: Hashable, Sendable {
    private struct Stretch: Hashable, Sendable {
        var count: Int
        /// How far its end is before the caret, less than 0 when the caret is in it or before it.
        var end: Int
        /// It was typed, and only has to stay as it is. Once a part is deleted it is a word like any other.
        var isTyped = false
        var start: Int { end + count }
    }

    private var stretches: [Stretch] = []
    /// Its lines, to find them again after the caret was somewhere else.
    private var lines: [[Character]] = []
    private static let (mostStretches, mostLines, longestLine) = (50, 40, 1000)

    var isEmpty: Bool { stretches.isEmpty }

    /// Whether any of these characters is a part of it.
    func holds(_ count: Int, endingBack end: Int = 0) -> Bool {
        stretches.contains { $0.end < end + count && $0.start > end }
    }

    /// The last characters before the caret came whole.
    /// - Parameter text: what to find again later, nothing for a word that was typed and only has to stay as it is.
    mutating func add(_ count: Int, endingBack end: Int = 0, text: String = "") {
        guard count > 0 else { return }
        stretches = stretches.suffix(Self.mostStretches - 1) + [Stretch(count: count, end: end, isTyped: text.isEmpty)]
        let new = text.split(whereSeparator: \.isNewline).map { Array($0.suffix(Self.longestLine)) }.filter { !lines.contains($0) }
        lines = (lines + new).suffix(Self.mostLines)
    }

    /// Text is written or deleted at the caret, which may be in the middle of a stretch.
    private mutating func split() {
        guard stretches.contains(where: { $0.end < 0 && $0.start > 0 }) else { return }
        stretches = stretches.flatMap { stretch in
            stretch.end < 0 && stretch.start > 0
                ? stretch.isTyped ? [] : [Stretch(count: stretch.start, end: 0), Stretch(count: -stretch.end, end: stretch.end)] : [stretch]
        }
    }

    mutating func insert(_ count: Int) {
        guard !stretches.isEmpty else { return }
        split()
        for at in stretches.indices where stretches[at].end >= 0 { stretches[at].end += count }
    }

    mutating func delete(_ count: Int) {
        guard !stretches.isEmpty else { return }
        split()
        stretches = stretches.compactMap { stretch in
            guard stretch.end >= 0 else { return stretch }
            let (end, start) = (max(stretch.end - count, 0), stretch.start - count)
            guard start > end, !stretch.isTyped || stretch.end >= count else { return nil }
            return Stretch(count: start - end, end: end, isTyped: stretch.isTyped)
        }
    }

    /// A selection, which is after the caret, goes with the next edit.
    mutating func deleteAhead(_ count: Int) {
        guard count > 0, !stretches.isEmpty else { return }
        move(by: count)
        delete(count)
    }

    mutating func move(by offset: Int) {
        for at in stretches.indices { stretches[at].end += offset }
    }

    /// The app shows another part of the text, or changed it: where is it now?
    /// - Parameter keeps: what is known stays known, and only what came back is looked for.
    mutating func find(before: String, after: String, keeps: Bool = false) {
        if !keeps { stretches = [] }
        guard !lines.isEmpty else { return }
        let (caret, whole) = (before.count, Array(before + after))
        for line in lines where line.count <= whole.count {
            for start in 0...(whole.count - line.count)
            where whole[start] == line[0] && whole[start..<start + line.count].elementsEqual(line) {
                let end = start + line.count
                // A short one is in many words.
                guard start == 0 || !Words.isWordCharacter(whole[start - 1]) || !Words.isWordCharacter(line[0]),
                    end == whole.count || !Words.isWordCharacter(whole[end]) || !Words.isWordCharacter(line[line.count - 1])
                else { continue }
                let stretch = Stretch(count: line.count, end: caret - end)
                if !stretches.contains(stretch) { stretches.append(stretch) }
            }
        }
        stretches = stretches.suffix(Self.mostStretches)
    }
}

extension TextState {
    /// Whether the word at the caret, or a part of it, came whole.
    var isWordGiven: Bool { given.holds(Words.current(in: before).count) }

    /// The words before a word, as `Words.context` reads them, but nothing of what came whole: this is what gets learned.
    /// - Parameter head: the text before the caret, or all but its end.
    func context(before word: Substring, in head: String) -> (previous: String?, earlier: String?) {
        let context = Words.context(before: word, in: head)
        guard !given.isEmpty, context.previous?.isEmpty == false else { return context }
        // From the end of a word back to the one before it.
        func last(in text: Substring) -> (word: Substring, back: Int, head: String) {
            let rest = String(text.dropLast { $0 == " " || $0 == "-" })
            return (Words.current(in: rest), before.count - rest.count, rest)
        }
        let first = last(in: head[..<word.startIndex])
        guard !given.holds(first.word.count, endingBack: first.back) else { return (nil, nil) }
        guard context.earlier?.isEmpty == false else { return context }
        let second = last(in: first.head[..<first.word.startIndex])
        return (context.previous, given.holds(second.word.count, endingBack: second.back) ? nil : context.earlier)
    }
}
