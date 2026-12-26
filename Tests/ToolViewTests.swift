import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// The action keys and what they open, in the real view.
extension ViewTests {
    @MainActor @Suite struct ToolViewTests {
        private static let copied = [
            ClipboardHistory.Item(content: .text("Strada Lungă 14, ap. 3"), found: Date.now.timeIntervalSince1970 - 20, pinned: true),
            ClipboardHistory.Item(content: .text("https://example.org/fireflies?page=2"), found: Date.now.timeIntervalSince1970 - 400),
            ClipboardHistory.Item(
                content: .text("Ne vedem la 7 în fața cinematografului?\nAduc eu biletele."), found: Date.now.timeIntervalSince1970 - 4000),
            ClipboardHistory.Item(content: .text("Casa verde, etajul 2"), found: Date.now.timeIntervalSince1970 - 11000),
            ClipboardHistory.Item(content: .text("firefly"), found: Date.now.timeIntervalSince1970 - 30000),
        ]

        @Test func theCalculatorWritesItsResult() throws {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: 452)
            let height = view.wholeHeight
            ViewTests.tap("calculator tool", in: view)
            for key in ["1", "2", "×", "4"] { ViewTests.tap(key, in: view) }
            #expect(field.text == "")
            #expect(view.wholeHeight == height)
            let bar = try #require(view.subviews.compactMap { $0 as? PanelBar }.first)
            #expect(bar.result.title(for: .normal) == "48")
            #expect(view.hitTest(CGPoint(x: bar.result.frame.midX, y: bar.result.frame.midY), with: nil) === bar.result)
            bar.result.sendActions(for: .touchUpInside)
            #expect(field.text == "48" && view.board.panel == nil)
            #expect(!view.subviews.contains { $0 is PanelBar })
            window.isHidden = true
        }

        @Test func theClipboardWritesWhatIsTapped() throws {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: 452)
            view.clips = .items(Self.copied)
            ViewTests.tap("clipboard tool", in: view)
            view.layoutIfNeeded()
            let list = try #require(view.subviews.compactMap { $0 as? ClipboardPanel }.first)
            #expect(list.items == Self.copied)
            // The tools stay in reach, and the list ends where the keys do.
            let tool = view.board.grid.rows[0][0].frame
            #expect(list.frame.minY >= view.barHeight + tool.y + tool.height)
            #expect(list.frame.maxY <= view.bounds.height)
            let table = try #require(list.subviews.compactMap { $0 as? UICollectionView }.first)
            list.collectionView(table, didSelectItemAt: IndexPath(item: 2, section: 0))
            #expect(field.text == Self.copied[2].content.preview)
            #expect(!view.subviews.contains { $0 is ClipboardPanel })
            window.isHidden = true
        }

        @Test func noSuggestionsStillLeaveRoomForThePanel() {
            let (window, view) = ViewTests.show(Field(), width: 452) { $0.suggests = false }
            #expect(view.barHeight == 0)
            ViewTests.tap("calculator tool", in: view)
            #expect(view.barHeight > 30)
            view.board.open(nil)
            #expect(view.barHeight == 0)
            window.isHidden = true
        }

        /// In the app a tap chooses a key, in any look, and nothing is typed.
        @Test(arguments: ["night", "taffy", "typewriter"], [452.0, 801]) func aTapChoosesAKey(_ look: String, _ width: Double) throws {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: width) { $0.wear(look) }
            var picked: [String] = []
            var places: [String: CGPoint] = [:]
            view.picked = { name, place in
                picked.append(name)
                places[name] = place
            }
            view.picking = .init(offered: Set(Hotkey.keys), marked: ["r": "Calculator"])
            view.layoutIfNeeded()
            for name in ["q", "r", "m", "space", "return", "delete", "clipboard tool"] { ViewTests.tap(name, in: view) }
            #expect(picked == ["q", "r", "m"])
            // Where a look with colors across all keys takes this key's from.
            let (q, m) = try (#require(places["q"]), #require(places["m"]))
            #expect((0...0.12).contains(q.x) && (0...0.3).contains(q.y) && (0.6...0.95).contains(m.x) && (0.5...0.75).contains(m.y))
            // A finger that goes elsewhere, or that scrolls the page, chooses nothing.
            let finger = Finger()
            finger.at = ViewTests.middle("a", in: view)
            view.touchesBegan([finger], with: nil)
            finger.at = ViewTests.middle("p", in: view)
            view.touchesEnded([finger], with: nil)
            finger.at = ViewTests.middle("a", in: view)
            view.touchesBegan([finger], with: nil)
            view.touchesCancelled([finger], with: nil)
            #expect(picked.count == 3 && field.text.isEmpty && view.board.panel == nil)
            let keys = try #require(view.accessibilityElements as? [NSObject]).compactMap { $0 as? KeyElement }
            let marked = try #require(keys.first { $0.name == "r" })
            #expect(marked.accessibilityValue == "Calculator" && marked.accessibilityActivate())
            #expect(try !#require(keys.first { $0.name == "space" }).accessibilityActivate())
            #expect(picked == ["q", "r", "m", "r"])
            // And afterwards it types again.
            view.picking = nil
            view.layoutIfNeeded()
            ViewTests.tap("q", in: view)
            #expect(field.text == "q" && picked.count == 4)
            window.isHidden = true
        }

        /// On the Typing page each key shows what it does, any of them can be chosen, and the keyboard is as before when that ends.
        @Test(arguments: ["night", "day", "taffy", "typewriter"]) func eachKeyShowsWhatItDoes(_ look: String) throws {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: 452) {
                $0.wear(look)
                ($0.hotkeys, $0.showsTools) = (["o": .tool(.emoji)], true)
                $0.shortcuts = [Shortcut(typed: "omw", text: "On my way!"), Shortcut(typed: "@@", text: "name@example.com")]
            }
            let plain = try #require(view.picture(scale: 1)?.cgImage?.dataProvider?.data as Data?)
            var picked: [String] = []
            view.picked = { name, _ in picked.append(name) }
            view.picking = .init(chosen: "o", uses: view.board.settings.keyUses)
            view.layoutIfNeeded()
            #expect(view.notesShown == view.board.grid.rows.joined().count)
            let names = ["o", "space", "layer", "delete", "shift", "return", "emoji", "undo tool"]
            for name in names { ViewTests.tap(name, in: view) }
            #expect(picked == names && field.text.isEmpty && !view.board.showsEmoji && view.board.panel == nil)
            let keys = try #require(view.accessibilityElements as? [NSObject]).compactMap { $0 as? KeyElement }
            // All keys, the globe too, and not the words above them, which are only an example.
            #expect(view.accessibilityElements?.count == keys.count && keys.count == view.board.grid.rows.joined().count)
            #expect(keys.first { $0.name == "o" }?.accessibilityValue == "Emoji, omw")
            #expect(keys.first { $0.name == "layer" }?.accessibilityValue == "@@" && keys.first { $0.name == "f" }?.accessibilityValue == nil)
            // A setting that changes meanwhile is on the key at once.
            view.board.settings.hotkeys = [:]
            view.picking?.uses = view.board.settings.keyUses
            view.layoutIfNeeded()
            #expect(keys.first { $0.name == "o" }?.accessibilityValue == "omw")
            view.picking = nil
            view.layoutIfNeeded()
            #expect(view.notesShown == 0)
            #expect(view.picture(scale: 1)?.cgImage?.dataProvider?.data as Data? == plain)
            ViewTests.tap("o", in: view)
            #expect(field.text == "o")
            window.isHidden = true
        }

        private nonisolated static let folder = ProcessInfo.processInfo.environment["LOOK_DIR"]

        /// Tools/look <simulator id> <folder> drawPicking
        @Test(.enabled(if: folder != nil)) func drawPicking() throws {
            let folder = try #require(Self.folder)
            for style in Style.made {
                let (window, view) = ViewTests.show(Field(), width: 452) {
                    $0.wear(style.id)
                    ($0.showsTools, $0.suggests, $0.showsNumbersOnLetters) = (false, false, false)
                }
                window.overrideUserInterfaceStyle = style.id == "day" ? .light : .dark
                view.drawsBoard = true
                view.picking = .init(offered: Set(Hotkey.keys), marked: ["c": "Clipboard", "r": "Calculator", "t": "Text", "l": "Text"], chosen: "k")
                view.frame.size.height = view.wholeHeight
                view.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat()
                format.scale = 2
                let picture = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
                    view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                }
                try picture.pngData()?.write(to: URL(filePath: "\(folder)/picking-\(style.id).png"))
                window.isHidden = true
            }
        }

        /// Each look with what its keys do.
        @Test(.enabled(if: folder != nil)) func drawUses() throws {
            let folder = try #require(Self.folder)
            for style in Style.made {
                let (window, view) = ViewTests.show(Field(), width: 452) {
                    $0.wear(style.id)
                    $0.spaceText = style.id == "gelato" ? "gelato" : ""
                    $0.hotkeys = ["o": .tool(.emoji), "k": .tool(.calculator), "c": .phrase("On my way"), "f": .tool(.clipboard)]
                    $0.shortcuts = ["@@", "omw", "vb", "address", "ab", "pls"].map { Shortcut(typed: $0, text: "text") }
                    if style.takesArtisans, var own = $0.style(style.id) {
                        for (name, artisan) in zip(["o", "p", style.id == "taffy" ? "space" : "m"], Artisan.allCases) { own.put(artisan, on: name) }
                        own.labelsArtisans = true
                        $0.keep(own)
                    }
                }
                window.overrideUserInterfaceStyle = style.id == "day" ? .light : .dark
                (view.drawsBoard, view.showsGlobe) = (true, true)
                view.picking = .init(chosen: "o", uses: view.board.settings.keyUses)
                view.frame.size.height = view.wholeHeight
                view.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat()
                format.scale = 2
                let picture = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
                    view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                }
                try picture.pngData()?.write(to: URL(filePath: "\(folder)/uses-\(style.id).png"))
                window.isHidden = true
            }
        }

        /// Tools/look <simulator id> <folder> ToolViewTests/draw
        @Test(.enabled(if: folder != nil)) func draw() async throws {
            let folder = try #require(Self.folder)
            for (name, width, dark, look) in [
                ("folded", 452.0, true, "night"), ("folded-light", 452, false, "day"), ("open", 669, true, "night"), ("turned", 801, false, "day"),
                ("taffy", 452, true, "taffy"), ("confetti", 669, false, "confetti"), ("typewriter", 452, true, "typewriter"),
            ] {
                let (window, view) = ViewTests.show(Field(), width: width, words: true) {
                    $0.wear(look)
                    $0.hotkeys = ["r": .tool(.calculator), "k": .phrase("Sunt pe drum")]
                }
                window.overrideUserInterfaceStyle = dark ? .dark : .light
                window.rootViewController!.view.backgroundColor = UIColor(white: dark ? 0.114 : 0.86, alpha: 1)
                view.clips = .items(Self.copied)
                func save(_ what: String) async throws {
                    view.frame.size.height = view.wholeHeight
                    view.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(150))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 2
                    let picture = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
                        window.rootViewController!.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    try picture.pngData()?.write(to: URL(filePath: "\(folder)/\(name)-\(what).png"))
                }
                for letter in ["s", "a"] { ViewTests.tap(letter, in: view) }
                try await save("rows")
                for (letter, what) in [("r", "hotkey"), ("k", "phrase")] {
                    let frame = view.board.frame(letter)
                    view.board.fingers.land(1, x: frame.midX, y: frame.midY, at: 1)
                    view.board.fingers.tick(2)
                    try await save(what)
                    view.board.fingers.move(1, x: frame.midX + 400, y: frame.midY, at: 2.1)
                    view.board.fingers.lift(1, x: frame.midX, y: frame.midY, at: 2.2)
                    view.board.open(nil)
                }
                let w = view.board.frame("w")
                view.board.fingers.land(1, x: w.midX, y: w.midY, at: 1)
                view.board.fingers.move(1, x: w.midX, y: w.midY + 30, at: 1.1)
                try await save("pulled")
                view.board.fingers.lift(1, x: w.midX, y: w.midY + 30, at: 1.2)
                view.board.open(.calculator)
                for key in ["1", "8", "4", "÷", "3", "×", "2"] { ViewTests.tap(key, in: view) }
                try await save("calculator")
                view.board.open(.clipboard)
                try await save("clipboard")
                view.board.open(nil)
                view.board.settings.showsNumberRow = true
                try await save("numbers")
                window.isHidden = true
            }
        }
    }
}

extension Board {
    fileprivate func frame(_ name: String) -> Rect { grid.rows.joined().first { Theme.name(of: $0.key) == name }!.frame }
}
