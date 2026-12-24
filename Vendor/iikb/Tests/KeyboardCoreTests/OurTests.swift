import Testing

@testable import KeyboardCore

/// What we changed in iikb's engine (CHANGES.md).
struct OurTests {
    static let grid = KeyGrid(
        Layouts.layout(for: LayoutContext(device: .phone, layer: .letters)), width: 400,
        metrics: KeyboardMetrics.phone(width: 400).grid, signature: "test")

    private func tap(_ letter: Character) -> Tap {
        let frame = Self.grid.frame(of: String(letter))!
        return Tap(x: frame.midX, y: frame.midY, key: String(letter))
    }

    @Test(arguments: [("wrold", "world"), ("teh", "the"), ("engien", "engine"), ("form", "from")])
    func swappedLettersTeachTheirOwnKeys(typed: String, word: String) {
        let pending = PendingWord(word: word, typed: typed, taps: typed.map(tap), retyped: [], ending: nil)
        let samples = pending.samples(on: Self.grid)
        #expect(samples.count == typed.count)
        for sample in samples { #expect(sample.intended == sample.tap.key) }
    }

    @Test func aWrongLetterFarAwayTeachesNothing() {
        let pending = PendingWord(word: "test", typed: "tesp", taps: "tesp".map(tap), retyped: [], ending: nil)
        #expect(pending.samples(on: Self.grid).map(\.intended) == ["t", "e", "s"])
    }

    @Test func aNeighborHitByMistakeStillTeaches() {
        let pending = PendingWord(word: "test", typed: "rest", taps: "rest".map(tap), retyped: [], ending: nil)
        #expect(pending.samples(on: Self.grid).map(\.intended) == ["t", "e", "s", "t"])
    }
}
