import Foundation

@testable import KeyboardCore

func phoneGrid(_ language: Language, _ letters: LetterLayout, width: Double = 390) -> KeyGrid {
    var context = LayoutContext(device: .phone, layer: .letters)
    context.languages = [language]
    context.letters = letters
    return KeyGrid(
        Layouts.layout(for: context), width: width, metrics: KeyboardMetrics.phone(width: width).grid,
        signature: context.signature)
}

private func resource(_ name: String) -> [UInt8] {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Sources/KeyboardEnglish/Resources")
    return [UInt8](try! Data(contentsOf: folder.appending(path: name)))
}

/// The shipped English words and emoji.
enum SessionReplay {
    static let lexicon = Lexicon(bytes: Bytes(resource("en.lexicon")))!
    static let catalog = EmojiCatalog(text: text("emoji.txt"), search: EmojiSearch(text: text("emoji-search.txt")))

    private static func text(_ name: String) -> String { String(decoding: resource(name), as: UTF8.self) }
}

enum SessionLogTests {
    struct Typist {
        var engine = TypingEngine()
        let host = ClippedDocument(window: 40)
        let grid = phoneGrid(.english, .qwerty)
        private var aim = 0

        init() {
            engine.log = SessionLog(build: "made up")
            engine.corrector = Corrector(source: SessionReplay.lexicon, network: nil)
            engine.emojiCatalog = SessionReplay.catalog
            engine.defersSuggestions = true
            engine.changeApp("com.example.chat")
            engine.update(InputTraits(returnKind: .send))
            report()
            engine.use(grid)
        }

        mutating func report() {
            engine.documentChanged(host)
            if var job = engine.suggestionJob() {
                job.run()
                engine.finish(job)
            }
        }

        mutating func type(_ text: String) {
            for character in text {
                let label = character == " " ? "space" : String(character)
                let key = grid.rows.joined().first {
                    character == " " ? $0.key.action == .space : $0.key.action == .character(label)
                }!
                let offsets = [(-3.0, 2.0), (2.5, -4.0), (4.0, 3.0), (-1.5, -2.5), (0.5, 5.0)]
                let (dx, dy) = offsets[aim % offsets.count]
                aim += 1
                let tap = Tap(x: key.frame.midX + dx, y: key.frame.midY + dy, key: character == " " ? " " : label)
                engine.handle(.type(key.key, tap), in: host)
                report()
            }
        }

        mutating func delete(_ count: Int = 1) {
            for _ in 0..<count {
                engine.handle(.down(Key(.delete), tapCount: 1), in: host)
                engine.handle(.up(Key(.delete)), in: host)
                report()
            }
        }

        mutating func pick(_ text: String) {
            engine.accept(engine.suggestions.first { $0.text == text }!, in: host)
            report()
        }
    }
}
