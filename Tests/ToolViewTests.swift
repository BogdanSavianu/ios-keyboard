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
            let height = view.barHeight + view.board.metrics.keysHeight
            ViewTests.tap("calculator tool", in: view)
            for key in ["1", "2", "×", "4"] { ViewTests.tap(key, in: view) }
            #expect(field.text == "")
            #expect(view.barHeight + view.board.metrics.keysHeight == height)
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

        private nonisolated static let folder = ProcessInfo.processInfo.environment["LOOK_DIR"]

        /// Tools/look <simulator id> <folder> ToolViewTests/draw
        @Test(.enabled(if: folder != nil)) func draw() async throws {
            let folder = try #require(Self.folder)
            for (name, width, dark) in [("folded", 452.0, true), ("folded-light", 452, false), ("open", 669, true), ("turned", 801, false)] {
                let (window, view) = ViewTests.show(Field(), width: width, words: true) {
                    $0.appearance = dark ? .dark : .light
                    $0.hotkeys = ["r": .tool(.calculator), "k": .phrase("Sunt pe drum")]
                }
                window.overrideUserInterfaceStyle = dark ? .dark : .light
                window.rootViewController!.view.backgroundColor = UIColor(white: dark ? 0.114 : 0.86, alpha: 1)
                view.clips = .items(Self.copied)
                func save(_ what: String) async throws {
                    view.frame.size.height = view.barHeight + view.board.metrics.keysHeight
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
