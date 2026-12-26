import Foundation
import Testing

@testable import KeyboardCore

@testable import KeyboardModel

/// What the app says about each key is what the keyboard does.
struct KeyUsesTests {
    private static let few: [Shortcut] = [
        Shortcut(typed: "@@", text: "name@example.com"), Shortcut(typed: "omw", text: "On my way!"), Shortcut(typed: "ok", text: "All right"),
        Shortcut(typed: "Șef", text: "Bună ziua"), Shortcut(typed: "1a", text: "First"), Shortcut(typed: "😀a", text: "Glad"), Shortcut(typed: "éa", text: "There"),
    ]

    @Test(arguments: [[], [.tools], [.numbers], [.tools, .numbers]] as [UpperRows], [true, false])
    func eachKeyOffersWhatIsSaid(_ rows: UpperRows, _ hasSmallNumbers: Bool) {
        let (_, board) = ToolTests.board {
            ($0.showsTools, $0.showsNumberRow, $0.showsNumbersOnLetters) = (rows.contains(.tools), rows.contains(.numbers), hasSmallNumbers)
            $0.hotkeys = ["o": .tool(.emoji), "f": .phrase("On my way"), "g": .phrase("")]
        }
        let uses = board.settings.keyUses
        let keys = board.grid.rows.joined().map(\.key)
        #expect(Set(uses.keys) == Set(keys.map { Theme.name(of: $0) } + ["globe"]))
        for key in keys {
            let said = uses[Theme.name(of: key)]
            #expect(said?.held == board.fingers.offer(key))
            #expect(said?.number == key.secondary)
        }
        #expect(uses["o"]?.hotkey == .tool(.emoji) && uses["f"]?.held == [.phrase("On my way"), .letter("f")])
        #expect(uses["g"]?.hotkey == nil && uses["q"]?.number == (hasSmallNumbers && !rows.contains(.numbers) ? "1" : nil))
    }

    @Test func theRomanianLettersAreOnTheirKeys() {
        let uses = Settings().keyUses
        #expect(uses["a"]?.accents == ["ă", "â"] && uses["i"]?.accents == ["î"] && uses["s"]?.accents == ["ș"] && uses["t"]?.accents == ["ț"])
        #expect(uses["e"]?.accents == ["é", "è"] && uses["d"]?.accents == ["đ"] && uses["f"]?.accents == [] && uses["space"]?.accents == [])
    }

    @Test func aShortcutIsOnTheKeyItBeginsWith() {
        var settings = Settings()
        settings.shortcuts = Self.few
        let uses = settings.keyUses
        #expect(uses["layer"]?.shortcuts.map(\.typed) == ["1a", "@@"] && uses["o"]?.shortcuts.map(\.typed) == ["ok", "omw"])
        #expect(uses["s"]?.shortcuts.map(\.typed) == ["Șef"] && uses["e"]?.shortcuts.map(\.typed) == ["éa"] && uses["emoji"]?.shortcuts.map(\.typed) == ["😀a"])
        settings.showsNumberRow = true
        #expect(settings.keyUses["1"]?.shortcuts.map(\.typed) == ["1a"])
        // None is left out, wherever it begins.
        #expect(settings.keyUses.values.flatMap(\.shortcuts).count == Self.few.count)
    }

    @Test func theOtherKeysSayWhatTheyDo() {
        var settings = Settings()
        settings.tools = [.undo, .calculator]
        let uses = settings.keyUses
        #expect(uses["space"]?.hold == .cursor && uses["space"]?.twice == .period && uses["shift"]?.twice == .capsLock)
        #expect(uses["undo tool"]?.hold == .repeats && uses["calculator tool"]?.hold == nil && uses["left tool"] == nil)
        settings.doubleSpacePeriod = false
        #expect(settings.keyUses["space"]?.twice == nil)
    }
}
