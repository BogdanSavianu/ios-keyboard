import KeyboardCore
import KeyboardModel
import KeyboardWords
import Metal
import Testing
import UIKit

@testable import KeyboardViews

/// The keyboard's view, touched as iOS touches it. Runs inside the app, on a simulator or a phone.
@MainActor @Suite(.serialized) struct ViewTests {
    /// Two knocks a few hundredths of a second apart feel like two haptics on glass.
    @Test(arguments: [Settings.Feel.tactile, .clicky, .apple])
    func aPressIsOneKnock(feel: Settings.Feel) {
        for touch in KeyHaptics.Touch.allCases {
            #expect(KeyHaptics.beats(feel, touch).count == (feel == .apple && touch == .release ? 0 : 1))
        }
    }

    /// Tactile and clicky are told apart by the finger alone, and what a key gives back is lighter than its press.
    @Test func tactileIsRoundAndClickySharp() {
        for touch in KeyHaptics.Touch.allCases {
            let (round, sharp) = (KeyHaptics.beats(.tactile, touch)[0], KeyHaptics.beats(.clicky, touch)[0])
            #expect(sharp.sharpness >= round.sharpness + 0.5)
            #expect(sharp.intensity > round.intensity)
        }
        for feel in [Settings.Feel.tactile, .clicky] {
            #expect(KeyHaptics.beats(feel, .release)[0].intensity < KeyHaptics.beats(feel, .letter)[0].intensity * 0.7)
        }
    }

    final class Field: TextDocument {
        var text = ""
        var textBeforeInput: String? { text }
        var textAfterInput: String? { "" }
        func insert(_ value: String) { text += value }
        func deleteBackward(_ count: Int) { text.removeLast(min(count, text.count)) }
        func moveCursor(by offset: Int) {}
    }

    final class Finger: UITouch {
        var at = CGPoint.zero
        var time = ProcessInfo.processInfo.systemUptime
        override func location(in view: UIView?) -> CGPoint { at }
        override var timestamp: TimeInterval { time }
    }

    private static let lists = WordLists()

    /// - Parameter words: with autocorrect, as on the phone. Without, letters come out as they are tapped.
    static func show(_ field: Field, width: Double, words: Bool = false, _ change: (inout Settings) -> Void = { _ in }) -> (UIWindow, KeyboardView) {
        var settings = Settings()
        settings.capitalizes = false
        change(&settings)
        let view = KeyboardView(document: field, settings: settings)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.isHidden = false
        view.frame = CGRect(x: 0, y: 0, width: width, height: 280)
        window.rootViewController!.view.addSubview(view)
        view.layoutIfNeeded()
        view.frame.size.height = view.wholeHeight
        view.layoutIfNeeded()
        view.board.sync(InputTraits(autocapitalization: .none))
        if words { view.board.use(lists.corrector()) }
        return (window, view)
    }

    static func middle(_ name: String, in view: KeyboardView) -> CGPoint {
        let frame = view.board.grid.rows.joined().first { Theme.name(of: $0.key) == name }!.frame
        return CGPoint(x: frame.midX, y: view.keysTop + frame.midY)
    }

    static func tap(_ name: String, in view: KeyboardView) {
        let finger = Finger()
        finger.at = middle(name, in: view)
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger], with: nil)
    }

    @Test func everyPointOfTheKeysTakesATouch() {
        for width in [452.0, 669, 801] {
            let (_, view) = Self.show(Field(), width: width)
            var missed = 0
            for x in stride(from: 0.5, to: width, by: 3) {
                for y in stride(from: 0.5, to: view.bounds.height, by: 3)
                where view.hitTest(CGPoint(x: x, y: y), with: nil) == nil { missed += 1 }
            }
            #expect(missed == 0)
            // iOS passes on no touches that land on clear pixels: this is the least that is not clear in 8 bits.
            #expect(view.backgroundColor!.cgColor.alpha * 255 >= 1)
        }
    }

    @Test(arguments: PressEffect.allCases.filter { $0 != .off }) func theLightComesWithTheTouch(_ effect: PressEffect) {
        let (_, view) = Self.show(Field(), width: 452) { $0.style.light.press = effect }
        let finger = Finger()
        finger.at = Self.middle("g", in: view)
        view.touchesBegan([finger], with: nil)
        // Known to the light before the touch returns, so its next picture shows it.
        #expect(view.lightIsPlaying)
        view.touchesEnded([finger], with: nil)
    }

    /// The phone unfolds and folds with a finger on a key: its letter comes once, and the next one is right.
    /// What the light is drawn on takes 12 MB on a phone: it is there only while something glows.
    @Test func theLightTakesMemoryOnlyWhileItShines() async throws {
        // Without its window the view is on no screen, and nothing is drawn.
        let (window, view) = Self.show(Field(), width: 452) { ($0.style.light.press, $0.style.light.background) = (.ring, .off) }
        defer { window.isHidden = true }
        view.lightPatience = 3
        view.come()
        #expect(!view.lightHasCanvas)
        Self.tap("g", in: view)
        #expect(view.lightHasCanvas)
        // A pause between two words is no reason to begin anew.
        try await Task.sleep(for: .seconds(1.5))
        #expect(view.lightHasCanvas)
        for _ in 0..<40 where view.lightHasCanvas { try await Task.sleep(for: .seconds(0.25)) }
        #expect(!view.lightHasCanvas)
        Self.tap("g", in: view)
        #expect(view.lightHasCanvas)
        view.board.showsEmoji = true
        #expect(!view.lightHasCanvas)

        // A background shines without a key, also at rest.
        let (_, other) = Self.show(Field(), width: 452) { ($0.style.light.press, $0.style.light.background) = (.ring, .wave) }
        other.come()
        #expect(other.lightHasCanvas)
    }

    @Test func foldingWithAFingerDownKeepsTheLetter() {
        let field = Field()
        let (window, view) = Self.show(field, width: 452)
        var expected = ""
        for (letter, width) in zip("mainelamunte".map(String.init), [801.0, 452, 669, 452, 801, 669].cycled(12)) {
            let finger = Finger()
            finger.at = Self.middle(letter, in: view)
            view.touchesBegan([finger], with: nil)
            view.frame.size.width = width
            view.layoutIfNeeded()
            view.touchesEnded([finger], with: nil)
            expected += letter
            #expect(field.text == expected)
        }
        #expect(expected.count == 12)
        window.isHidden = true
    }

    /// Eight letters a second with fingers overlapping, more than anybody types for long, each effect on its own.
    @Test(arguments: [
        (452.0, PressEffect.ripple, BackgroundEffect.off, true, false), (801, .ripple, .wave, true, false), (669, .heat, .rain, false, false),
        (452, .ring, .off, true, true), (801, .ring, .wave, false, true),
    ])
    func fastTypingStaysSmooth(width: Double, press: PressEffect, background: BackgroundEffect, words: Bool, isBoard: Bool) async throws {
        let field = Field()
        let (window, view) = Self.show(field, width: width, words: words) {
            if isBoard { $0.keep(BoardTests.board()) }
            ($0.style.light.press, $0.style.light.background) = (press, background)
        }
        // As on the phone, where it was built: it reads each sentence again after every word.
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../build/model/sentence.model")
        if words { view.board.engine.corrector?.sentence = SentenceModel(url: file) }
        let frames = FrameWatch()
        var times: [Double] = []
        let letters = Array("maine mergem la munte si apoi we go home to watch the game ").map(String.init)
        var expected = ""
        var held: Finger?
        try await Task.sleep(for: .seconds(1))
        view.lightWatch = LightWatch()
        frames.start()
        for step in 0..<100 {
            let letter = letters[step % letters.count]
            expected += letter
            let finger = Finger()
            finger.at = Self.middle(letter == " " ? "space" : letter, in: view)
            times.append(Self.time { view.touchesBegan([finger], with: nil) })
            try await Task.sleep(for: .milliseconds(35))
            // The finger before lifts after this one landed.
            if let held {
                held.time = ProcessInfo.processInfo.systemUptime
                times.append(Self.time { view.touchesEnded([held], with: nil) })
            }
            held = finger
            try await Task.sleep(for: .milliseconds(88))
        }
        frames.stop()
        if let held { view.touchesEnded([held], with: nil) }
        if words {
            #expect(field.text.hasPrefix("mâine mergem la munte și apoi we go home to watch the game "))
        } else {
            #expect(field.text == expected)
        }
        times.sort()
        let share = times[Int(Double(times.count) * 0.95)]
        print(
            "MEASURED \(Int(width)) pt \(press.rawValue) over \(background.rawValue)\(words ? " with words" : "")\(isBoard ? " on a board with holes" : ""): touch half under "
                + String(format: "%.2f ms, 95 %% under %.2f ms, most %.2f ms; ", times[times.count / 2], share, times.last!)
                + "\(frames.late) of \(frames.count) frames late, longest \(String(format: "%.0f", frames.longest)) ms")
        #expect(share < 4)
        let tally = view.board.takeLog().tally
        if tally.reread > 0 {
            print(
                "MEASURED \(Int(width)) pt sentence model: a space waited "
                    + String(format: "%.2f ms", Double(tally.rereadTime) / Double(tally.reread) / 1000)
                    + " for it on average, \(tally.rereadSlowly) of \(tally.reread) times over 50 ms")
        }
        let light = view.lightWatch
        let waits = light.waits.sorted()
        print(
            "MEASURED \(Int(width)) pt light: \(light.late) of \(light.pictures) pictures late; from the press to the screen half under "
                + String(format: "%.0f ms, 95 %% under %.0f ms", waits[waits.count / 2], waits[waits.count * 95 / 100])
                + String(format: ", drawing half under %.2f ms, 95 %% under %.2f ms", light.drawing(0.5), light.drawing(0.95)))
        #expect(light.pictures > 400 && waits.count == 100)
        #expect(waits[50] < 50)
        window.isHidden = true
    }

    @Test func theBarOffersWordsAndPutsThemIn() async throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 452, words: true)
        #expect(view.barHeight > 30)
        for letter in ["s", "t"] { Self.tap(letter, in: view) }
        try await Task.sleep(for: .milliseconds(200))
        let slots = view.bar.slots
        #expect(slots.count == 3)
        #expect(slots.first?.suggestion?.text == "st")
        // VoiceOver reads them before the keys.
        let read = (view.accessibilityElements ?? []).compactMap { $0 as? SuggestionBar.Slot }
        #expect(read.count == 3)
        let word = try #require(slots.dropFirst().first)
        let wanted = try #require(word.suggestion?.text)
        let finger = Finger()
        finger.at = CGPoint(x: word.frame.midX, y: word.frame.midY)
        view.bar.touchesBegan([finger], with: nil)
        view.bar.touchesEnded([finger], with: nil)
        #expect(field.text == wanted + " ")
        // A finger that slides off a word leaves it.
        try await Task.sleep(for: .milliseconds(200))
        let before = field.text
        view.bar.touchesBegan([finger], with: nil)
        finger.at.y = 200
        view.bar.touchesEnded([finger], with: nil)
        #expect(field.text == before)
        window.isHidden = true
    }

    /// After a correction a button in front of the words takes it back, and only the first word makes room for it.
    @Test func theUndoButtonTakesACorrectionBack() async throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 452, words: true)
        for letter in ["t", "e", "h"] { Self.tap(letter, in: view) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(view.bar.undo.choice == nil)
        let others = view.bar.slots.dropFirst().map(\.frame)
        for letter in ["space", "d", "o"] { Self.tap(letter, in: view) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(field.text.lowercased() == "the do")
        #expect(view.bar.undo.accessibilityLabel?.lowercased() == "undo, back to teh")
        #expect(view.bar.slots.dropFirst().map(\.frame) == others)
        #expect(!view.bar.slots[0].frame.intersects(view.bar.undo.frame))
        if let folder = ProcessInfo.processInfo.environment["LOOK_DIR"] {
            let picture = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
            try picture.pngData()?.write(to: URL(filePath: "\(folder)/undo.png"))
        }
        let finger = Finger()
        finger.at = CGPoint(x: view.bar.undo.frame.midX, y: view.bar.undo.frame.midY)
        view.bar.touchesBegan([finger], with: nil)
        view.bar.touchesEnded([finger], with: nil)
        #expect(field.text.lowercased() == "teh do")
        #expect(view.bar.undo.choice == nil)
        window.isHidden = true
    }

    /// Held, a word can be removed: the bar asks, and either answer or the next letter brings the words back.
    @Test func aHeldSuggestionCanBeRemoved() async throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 452, words: true)
        defer { window.isHidden = true }
        var saved = 0
        view.refused = { saved += 1 }
        for letter in ["t", "h"] { Self.tap(letter, in: view) }
        try await Task.sleep(for: .milliseconds(200))
        let bar = view.bar
        func press(_ slot: SuggestionBar.Slot, holds: Bool = false) async throws {
            let finger = Finger()
            finger.at = CGPoint(x: slot.frame.midX, y: slot.frame.midY)
            bar.touchesBegan([finger], with: nil)
            if holds { try await Task.sleep(for: .milliseconds(700)) }
            bar.touchesEnded([finger], with: nil)
        }
        let word = try #require(bar.slots[1].suggestion), before = bar.slots.map(\.choice), frames = bar.slots.map(\.frame)
        // What was typed is not ours to remove.
        #expect(!bar.slots[0].refuses && bar.slots[1].refuses)
        try await press(bar.slots[1], holds: true)
        #expect(field.text.lowercased() == "th" && bar.slots.map(\.choice) == [.refuse(word), nil, .cancel])
        if let folder = ProcessInfo.processInfo.environment["PICTURES"] {
            let picture = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
            try picture.pngData()?.write(to: URL(filePath: "\(folder)/refuse.png"))
        }
        // A tap that was still meant for a word is no answer.
        try await press(bar.slots[0])
        #expect(bar.asked == word && saved == 0)
        try await Task.sleep(for: .milliseconds(500))
        try await press(bar.slots[2])
        #expect(bar.slots.map(\.choice) == before && bar.slots.map(\.frame) == frames && field.text.lowercased() == "th" && saved == 0)
        try await press(bar.slots[1], holds: true)
        Self.tap("i", in: view)
        try await Task.sleep(for: .milliseconds(200))
        #expect(bar.asked == nil && bar.slots.map(\.frame) == frames && field.text.lowercased() == "thi")
        Self.tap("delete", in: view)
        try await Task.sleep(for: .milliseconds(200))
        try await press(bar.slots[1], holds: true)
        try await Task.sleep(for: .milliseconds(500))
        try await press(bar.slots[0])
        try await Task.sleep(for: .milliseconds(200))
        #expect(saved == 1 && field.text.lowercased() == "th" && bar.asked == nil)
        #expect(bar.slots.count == 3 && !bar.slots.contains { $0.suggestion?.text.lowercased() == word.text.lowercased() })
    }

    /// Thumbs land a little high: a tap at the bar's lower edge was meant for the key under it, and so is any tap while no
    /// words are there.
    /// A tool right under it gets less of the edge: one that opens by mistake costs more than a letter.
    @Test(arguments: [(false, 4.0), (true, 2)], ["night", "taffy"]) func theBarLeavesItsLowerEdgeToTheKeys(_ rows: (Bool, Double), _ look: String) async throws {
        let (showsTools, edge) = rows
        let (window, view) = Self.show(Field(), width: 452, words: true) {
            $0.showsTools = showsTools
            $0.wear(look)
        }
        for letter in ["s", "t"] { Self.tap(letter, in: view) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(view.bar.slots.allSatisfy { $0.suggestion != nil })
        for slot in view.bar.slots {
            // Taffy's waves are over the words, and these in the middle of what is left.
            let waves = look == "taffy" ? Case.waves : 0
            #expect(slot.frame.minY >= waves + 2 && abs(slot.frame.midY - (waves + view.barHeight) / 2) < 0.51, "\(look): \(slot.frame)")
            #expect(view.hitTest(CGPoint(x: slot.frame.midX, y: view.barHeight / 2), with: nil) === view.bar)
            #expect(view.hitTest(CGPoint(x: slot.frame.midX, y: view.barHeight - edge), with: nil) === view)
        }
        view.bar.show([], theme: Theme(.night), metrics: view.board.metrics)
        #expect(view.hitTest(CGPoint(x: view.bounds.midX, y: view.barHeight / 2), with: nil) === view)
        window.isHidden = true
    }

    /// Where no words are offered the bar takes no room.
    @Test func noBarWithoutSuggestions() {
        let (_, off) = Self.show(Field(), width: 452) { $0.suggests = false }
        #expect(off.barHeight == 0)
        let (_, view) = Self.show(Field(), width: 452, words: true)
        view.board.sync(InputTraits(kind: .email))
        #expect(view.barHeight == 0)
    }

    /// Between the buttons of the emoji there is nothing: the return key is still under there.
    @Test(arguments: [452.0, 669, 801]) func theKeysUnderTheEmojiAreAway(width: Double) {
        let field = Field()
        let (window, view) = Self.show(field, width: width)
        view.board.showsEmoji = true
        for x in stride(from: 1.0, to: width, by: 9) {
            for y in stride(from: 1.0, to: view.bounds.height, by: 9) {
                let finger = Finger()
                finger.at = CGPoint(x: x, y: y)
                view.touchesBegan([finger], with: nil)
                view.touchesEnded([finger], with: nil)
            }
        }
        #expect(field.text.isEmpty)
        view.board.showsEmoji = false
        let finger = Finger()
        finger.at = Self.middle("g", in: view)
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger], with: nil)
        #expect(field.text == "g")
        window.isHidden = true
    }

    @Test func theEmojiOpenAtOnce() async throws {
        let (window, view) = Self.show(Field(), width: 452)
        var took: [Double] = []
        view.openedEmoji = { took.append($0 * 1000) }
        // The first time also pays for UIKit's first list in the process, which only a phone can judge.
        for _ in 0..<4 {
            try await Task.sleep(for: .seconds(1.5))
            view.board.showsEmoji = true
            try await Task.sleep(for: .milliseconds(300))
            view.board.showsEmoji = false
        }
        print("MEASURED emoji open in \(took.map { String(format: "%.0f", $0) }.joined(separator: ", ")) ms")
        #expect(took.count == 4)
        #expect(took.dropFirst().sorted()[1] < 50)
        window.isHidden = true
    }

    /// From the letters to the numbers and back, with a rest between, as happens in the middle of a sentence.
    @Test func otherKeysComeAtOnce() async throws {
        let (window, view) = Self.show(Field(), width: 452)
        var times: [Double] = []
        for _ in 0..<8 {
            try await Task.sleep(for: .seconds(0.7))
            let finger = Finger()
            finger.at = Self.middle("layer", in: view)
            times.append(Self.time { view.touchesBegan([finger], with: nil) })
            view.touchesEnded([finger], with: nil)
        }
        print("MEASURED other keys in \(times.map { String(format: "%.1f", $0) }.joined(separator: ", ")) ms")
        #expect(times.sorted()[4] < 16)
        window.isHidden = true
    }

    @Test func aTouchAfterItLeftTypesNothing() {
        let field = Field()
        let (window, view) = Self.show(field, width: 452)
        let finger = Finger()
        finger.at = Self.middle("g", in: view)
        view.leave()
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger], with: nil)
        #expect(field.text.isEmpty)
        view.come()
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger], with: nil)
        #expect(field.text == "g")
        window.isHidden = true
    }

    @Test func voiceOverFindsEveryKeyAndTypes() throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 801)
        func keys() -> [KeyElement] { (view.accessibilityElements ?? []).compactMap { $0 as? KeyElement } }
        func key(_ name: String) throws -> KeyElement { try #require(keys().first { $0.accessibilityIdentifier == name }) }
        #expect(keys().count == view.board.grid.rows.joined().count { $0.key.action != .nextKeyboard })
        #expect(keys().allSatisfy { !($0.accessibilityLabel ?? "").isEmpty })
        #expect(keys().allSatisfy { view.bounds.contains($0.accessibilityFrameInContainerSpace) })
        _ = try key("s").accessibilityActivate()
        _ = try key("shift").accessibilityActivate()
        #expect(try key("a").accessibilityLabel == "A")
        #expect(try key("shift").accessibilityValue == "On")
        for name in ["a", "space", "layer"] { _ = try key(name).accessibilityActivate() }
        _ = try key("5").accessibilityActivate()
        #expect(field.text == "sA 5")
        // A key VoiceOver still holds after the letters came back does nothing, not the letter that took its place.
        let five = try key("5")
        for name in ["space", "layer"] where view.board.engine.layer != .letters { _ = try key(name).accessibilityActivate() }
        #expect(view.board.engine.layer == .letters)
        let before = field.text
        #expect(!five.accessibilityActivate())
        #expect(field.text == before)
        window.isHidden = true
    }

    /// The keys write the search, the bar shows what was found, and a tap on one puts it in the text.
    @Test func anEmojiIsSearchedForAndPicked() throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 452)
        defer { window.isHidden = true }
        let height = view.wholeHeight
        view.board.showsEmoji = true
        view.board.searchEmoji(true)
        view.layoutIfNeeded()
        #expect(view.wholeHeight == height)
        var times: [Double] = []
        let bar = try #require(view.subviews.compactMap { $0 as? EmojiSearchBar }.first)
        var drawn: [Double] = []
        for letter in "inima" {
            times.append(Self.time { Self.tap(String(letter), in: view) })
            drawn.append(Self.time { bar.look(); bar.layoutIfNeeded() })
        }
        for (what, times) in [("a letter of an emoji search", times), ("then drawing what it found", drawn)] {
            print("MEASURED \(what): \(times.map { String(format: "%.1f", $0) }.joined(separator: ", ")) ms")
        }
        #expect(field.text == "")
        #expect(bar.found.first == "❤️")
        bar.pick("❤️")
        #expect(field.text == "❤️")
        // Thumbs land a little high: right above the keys a tap is a key's.
        #expect(!bar.point(inside: CGPoint(x: 300, y: bar.bounds.height - 3), with: nil))
        #expect(bar.point(inside: CGPoint(x: 300, y: bar.bounds.midY), with: nil))
        bar.close()
        #expect(view.board.showsEmoji && view.subviews.contains { $0 is EmojiPanel } && !view.subviews.contains { $0 is EmojiSearchBar })
        view.board.showsEmoji = false
        Self.tap("g", in: view)
        #expect(field.text == "❤️g")
    }

    /// Only Apple's emoji keyboard can put a sticker in. The button leads there as the globe does, and is not there without it.
    @Test func theStickersLeadToApplesKeyboard() throws {
        let (window, view) = Self.show(Field(), width: 452)
        defer { window.isHidden = true }
        for isOffered in [false, true] {
            view.offersStickers = isOffered
            view.board.showsEmoji = true
            view.layoutIfNeeded()
            let panel = try #require(view.subviews.compactMap { $0 as? EmojiPanel }.first)
            panel.layoutIfNeeded()
            #expect(panel.stickers.isHidden != isOffered)
            #expect(panel.stickers.actions(forTarget: view, forControlEvent: .touchUpInside)?.isEmpty == false)
            let middle = panel.convert(CGPoint(x: panel.stickers.frame.midX, y: panel.stickers.frame.midY), to: view)
            if isOffered { #expect(view.hitTest(middle, with: nil) === panel.stickers) }
            view.board.showsEmoji = false
        }
    }

    @Test func onlyAnEmojiWithSkinTonesOpensThemWhenHeld() {
        let panel = EmojiPanel(history: EmojiHistory(), scale: 3)
        #expect(panel.hasTones("👍") && panel.hasTones("👍🏽"))
        #expect(!panel.hasTones("😂") && !panel.hasTones("🚗"))
    }

    @Test func addressesAndNumbersAreTypedAsTheyAre() {
        for (type, isText) in [(UIKeyboardType.default, true), (.twitter, true), (.URL, false), (.emailAddress, false), (.numberPad, false), (.webSearch, false)] {
            #expect(FieldTraits(Proxy(type)).traits.smartPunctuation == isText)
        }
        #expect(!FieldTraits(Proxy(.default, dashes: .no)).traits.smartPunctuation)
        for type in [UIKeyboardType.URL, .emailAddress, .webSearch] { #expect(FieldTraits(Proxy(type)).traits.isPrivate) }
        #expect(!FieldTraits(Proxy(.default)).traits.isPrivate)
        for content in [UITextContentType.password, .newPassword, .username, .oneTimeCode, .creditCardNumber] {
            #expect(FieldTraits(Proxy(.default, content: content)).traits.isPrivate)
        }
        #expect(FieldTraits(Proxy(.default, isSecure: true)).traits.isPrivate)
        // A password may have the signs of a shortcut in it. An address is where "@@" is wanted.
        #expect(!FieldTraits(Proxy(.default, isSecure: true)).traits.takesShortcuts)
        for content in [UITextContentType.password, .newPassword, .oneTimeCode] {
            #expect(!FieldTraits(Proxy(.default, content: content)).traits.takesShortcuts)
            #expect(!FieldTraits(Proxy(.default, content: content)).traits.smartPunctuation, "no sign of it is changed")
        }
        for content in [UITextContentType.emailAddress, .username] { #expect(FieldTraits(Proxy(.default, content: content)).traits.takesShortcuts) }
        #expect(FieldTraits(Proxy(.emailAddress)).traits.takesShortcuts)
    }

    /// As measured on iOS 27.3 in Safari, private and not, in an app's web view, and in fields of UIKit and SwiftUI.
    @Test func webPagesArePrivateAndAppsAreNot() {
        func traits(_ correction: UITextAutocorrectionType, _ look: UIKeyboardAppearance) -> InputTraits {
            FieldTraits(Proxy(.default, correction: correction, look: look)).traits
        }
        #expect(traits(.yes, .default).isPrivate)
        #expect(traits(.yes, .default).autocorrection)
        #expect(traits(.no, .default).isPrivate)
        for look in [UIKeyboardAppearance.light, .dark] {
            #expect(!traits(.yes, look).isPrivate)
            #expect(!traits(.default, look).isPrivate)
        }
        // An app that draws its own text says nothing at all. So does iOS for a moment between two fields, when the page's text may still be there.
        #expect(!traits(.default, .default).isPrivate)
        let between = Proxy(.default, correction: .default, look: .default)
        #expect(FieldTraits(between, afterPrivate: true).traits.isPrivate)
        #expect(!FieldTraits(Proxy(.default, correction: .default, look: .dark), afterPrivate: true).traits.isPrivate)
    }

    @Test func nothingStaysAfterItIsClosed() {
        weak var gone: KeyboardView?
        autoreleasepool {
            let (window, view) = Self.show(Field(), width: 452)
            view.board.showsEmoji = true
            view.layoutIfNeeded()
            view.leave()
            gone = view
            view.removeFromSuperview()
            window.isHidden = true
        }
        NSObject.cancelPreviousPerformRequests(withTarget: gone as Any)
        #expect(gone == nil)
    }

    /// What Metal sets up is kept for the next keyboard, not made at every opening. Two at a time never draw with the same one.
    @Test func theLightIsSetUpOnce() throws {
        let one = try #require(LightDrawing.take()), other = try #require(LightDrawing.take())
        #expect(one !== other)
        one.giveBack()
        let next = try #require(LightDrawing.take())
        #expect(next !== other)
        next.giveBack()
    }

    /// iOS keeps a keyboard for each app somebody typed in, in one process. Only the one that is seen may have pictures, and the others look as before
    /// when their app is back.
    @Test func onlyTheKeyboardThatIsSeenHasPictures() throws {
        let shown = (0..<4).map { _ in
            Self.show(Field(), width: 452) {
                $0.style.artisans = ["space": .coral, "return": .river]
                var housing = Housing(Tint(0xD0D2D8), .metal)
                housing.hasHoles = true
                $0.style.housing = housing
            }
        }
        defer { for (window, _) in shown { window.isHidden = true } }
        let views = shown.map(\.1)
        func typeSpace(in view: KeyboardView) {
            let finger = Finger()
            finger.at = Self.middle("space", in: view)
            view.touchesBegan([finger], with: nil)
            view.touchesEnded([finger], with: nil)
        }
        // With a space typed, since that lights up the undo key.
        typeSpace(in: views[0])
        views[0].leave()
        views[0].come()
        views[0].layoutIfNeeded()
        let before = try #require(views[0].picture()?.pngData())
        for (place, view) in views.enumerated() {
            view.come()
            view.layoutIfNeeded()
            typeSpace(in: view)
            #expect(view.lightHasCanvas && view.pictureBytes > 1_000_000)
            // Two ways to go: the keyboard was closed while it was lit, or the app went away with it.
            if place % 2 == 0 { view.leave() } else { view.isAway = true }
            for old in views[..<place] { #expect(old.pictureBytes == 0 && !old.lightHasCanvas && old.rests) }
        }
        for view in views[..<3] {
            view.come()
            let time = Self.time { view.layoutIfNeeded() }
            print("MEASURED a keyboard drawn again after another app: \(String(format: "%.1f", time)) ms")
            #expect(view.picture()?.pngData() == before)
            view.leave()
        }
        for view in views { #expect(view.rests || view === views[2] || view.isAway) }
    }

    /// The next app's keyboard can come before the last one goes, and iOS can say that an app is gone while its keyboard is used.
    @Test func aKeyboardThatGoesLateRestsAndATouchWakesIt() async throws {
        let shown = (0..<2).map { _ in Self.show(Field(), width: 452) { $0.style.artisans = ["space": .coral] } }
        defer { for (window, _) in shown { window.isHidden = true } }
        let (old, new) = (shown[0].1, shown[1].1)
        old.come()
        new.come()
        #expect(!old.rests)
        old.leave()
        try await Task.sleep(for: .seconds(1))
        #expect(old.rests && old.pictureBytes == 0 && !new.rests)

        new.isAway = true
        new.trimMemory()
        #expect(new.rests)
        let finger = Finger()
        finger.at = Self.middle("space", in: new)
        new.touchesBegan([finger], with: nil)
        new.touchesEnded([finger], with: nil)
        new.layoutIfNeeded()
        #expect(!new.rests && new.pictureBytes > 1_000_000)
    }

    /// Memory is short while somebody types: the keys look the same and light up again.
    @Test func aMemoryWarningChangesNothingOnTheKeys() throws {
        let (window, view) = Self.show(Field(), width: 452) {
            $0.style.artisans = ["space": .coral, "return": .river]
        }
        defer { window.isHidden = true }
        let before = try #require(view.picture()?.pngData())
        for _ in 0..<5 { view.trimMemory() }
        view.layoutIfNeeded()
        #expect(view.picture()?.pngData() == before)
        #expect(!view.lightHasCanvas)
        let finger = Finger()
        finger.at = Self.middle("space", in: view)
        view.touchesBegan([finger], with: nil)
        #expect(view.lightHasCanvas)
        view.touchesEnded([finger], with: nil)
    }

    /// Near the limit iOS ends the keyboard in the middle of a word, so the light has to do without. Typing goes on, and it comes back.
    @Test func withLittleMemoryLeftTheLightGoesFirst() throws {
        let field = Field()
        let (window, view) = Self.show(field, width: 452) { _ in }
        defer { window.isHidden = true }
        func type(_ name: String) {
            let finger = Finger()
            finger.at = Self.middle(name, in: view)
            view.touchesBegan([finger], with: nil)
            view.touchesEnded([finger], with: nil)
        }
        type("a")
        #expect(view.lightHasCanvas && view.openParts == [.light])
        // A warning with enough left, or one about the whole phone.
        view.memoryLeft = { 33 }
        view.trimMemory()
        #expect(view.lightHasCanvas)
        view.leave()
        view.come()
        view.layoutIfNeeded()
        type("s")
        #expect(!view.lightHasCanvas && view.openParts.isEmpty)
        view.memoryLeft = { 130 }
        type("d")
        #expect(view.lightHasCanvas)
        view.leave()
        view.come()
        view.layoutIfNeeded()
        type("f")
        view.memoryLeft = { 20 }
        view.trimMemory()
        #expect(!view.lightHasCanvas)
        type("g")
        #expect(!view.lightHasCanvas)
        #expect(field.text.lowercased() == "asdfg")
    }

    /// iOS didn't say that the other keyboard went.
    @Test func withLittleMemoryLeftOnlyTheNewestKeyboardHasPictures() async throws {
        let shown = (0..<2).map { _ in Self.show(Field(), width: 452) { _ in } }
        defer { for (window, _) in shown { window.isHidden = true } }
        let (old, new) = (shown[0].1, shown[1].1)
        for left in [130.0, 50] {
            for view in [old, new] { view.memoryLeft = { left } }
            old.come()
            new.come()
            try await Task.sleep(for: .seconds(1.5))
            #expect(old.rests == (left == 50) && !new.rests)
        }
    }

    /// A keyboard that gave its pictures back although it is seen must not stay blank.
    @Test func aRestedKeyboardThatIsSeenComesBack() async throws {
        let shown = (0..<2).map { _ in Self.show(Field(), width: 452) { _ in } }
        defer { for (window, _) in shown { window.isHidden = true } }
        let (old, new) = (shown[0].1, shown[1].1)
        for view in [old, new] { view.memoryLeft = { 50 } }
        old.come()
        old.board.showsEmoji = true
        new.come()
        try await Task.sleep(for: .seconds(1.5))
        #expect(old.rests)
        // The one in front goes, and iOS doesn't tell the other that it is seen again.
        new.leave()
        old.layoutIfNeeded()
        #expect(!old.rests)

        // It is touched while the emoji are open.
        new.come()
        try await Task.sleep(for: .seconds(1.5))
        #expect(old.rests)
        old.touchesBegan([Finger()], with: nil)
        #expect(!old.rests)
        // And from then on it is the newest: a warning doesn't blank it for the other.
        old.trimMemory()
        new.trimMemory()
        try await Task.sleep(for: .seconds(1.5))
        #expect(!old.rests && new.rests)
    }

    /// With only a background there is no light under the finger, but a key brings the background back.
    @Test func aBackgroundComesBackWithTheMemory() {
        let (window, view) = Self.show(Field(), width: 452) { ($0.style.light.press, $0.style.light.background) = (.off, .wave) }
        defer { window.isHidden = true }
        view.leave()
        view.memoryLeft = { 30 }
        view.come()
        view.layoutIfNeeded()
        #expect(!view.lightHasCanvas)
        view.memoryLeft = { 130 }
        let finger = Finger()
        finger.at = Self.middle("a", in: view)
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger], with: nil)
        #expect(view.lightHasCanvas)
    }

    /// Each picture of the light takes up to 4 MB, and iOS keeps the keyboard for days.
    @Test func whatTheLightWasDrawnOnIsLetGo() async throws {
        let (window, view) = Self.show(Field(), width: 452) { _ in }
        defer { window.isHidden = true }
        let canvases = NSHashTable<AnyObject>.weakObjects()
        for _ in 0..<6 {
            let finger = Finger()
            finger.at = Self.middle("g", in: view)
            view.touchesBegan([finger], with: nil)
            view.touchesEnded([finger], with: nil)
            try autoreleasepool { canvases.add(try #require(view.lightCanvas)) }
            try await Task.sleep(for: .milliseconds(150))
            view.leave()
            view.come()
            view.layoutIfNeeded()
        }
        view.leave()
        for _ in 0..<20 where !canvases.allObjects.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(canvases.allObjects.isEmpty)
    }

    /// The chip is given the same few pieces of memory again and again.
    @Test func theLightsMemoryIsUsedAgain() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let (queue, buffers) = (try #require(device.makeCommandQueue()), Buffers(device: device))
        for value in 0..<50 {
            let picture = try #require(queue.makeCommandBuffer())
            for length in [2_000, 9_000] {
                let bytes = [UInt8](repeating: UInt8(value), count: length)
                let buffer = try #require(buffers.take(bytes, length: length, for: picture))
                #expect(buffer.length >= length && buffer.contents().load(fromByteOffset: length - 1, as: UInt8.self) == UInt8(value))
            }
            picture.commit()
            picture.waitUntilCompleted()
        }
        #expect((2...6).contains(buffers.count))
    }

    private static func time(_ work: () -> Void) -> Double {
        let start = CACurrentMediaTime()
        work()
        // The commit is part of the price of a touch.
        CATransaction.flush()
        return (CACurrentMediaTime() - start) * 1000
    }
}

/// A field that only says what it wants.
@MainActor private final class Proxy: NSObject, UITextDocumentProxy {
    var keyboardType: UIKeyboardType
    var smartDashesType: UITextSmartDashesType
    var textContentType: UITextContentType!
    var isSecureTextEntry: Bool
    var autocorrectionType: UITextAutocorrectionType
    var keyboardAppearance: UIKeyboardAppearance

    init(
        _ type: UIKeyboardType, dashes: UITextSmartDashesType = .default, content: UITextContentType? = nil, isSecure: Bool = false,
        correction: UITextAutocorrectionType = .default, look: UIKeyboardAppearance = .default
    ) {
        (keyboardType, smartDashesType, textContentType, isSecureTextEntry) = (type, dashes, content, isSecure)
        (autocorrectionType, keyboardAppearance) = (correction, look)
    }

    var documentContextBeforeInput: String? { nil }
    var documentContextAfterInput: String? { nil }
    var selectedText: String? { nil }
    var documentInputMode: UITextInputMode? { nil }
    let documentIdentifier = UUID()
    var hasText: Bool { false }
    func adjustTextPosition(byCharacterOffset offset: Int) {}
    func setMarkedText(_ markedText: String, selectedRange: NSRange) {}
    func unmarkText() {}
    func insertText(_ text: String) {}
    func deleteBackward() {}
}

extension [Double] {
    fileprivate func cycled(_ length: Int) -> [Double] { (0..<length).map { self[$0 % count] } }
}

/// Counts the frames our main thread was too late for.
@MainActor private final class FrameWatch {
    private(set) var count = 0
    private(set) var late = 0
    private(set) var longest = 0.0
    private var last = 0.0
    private var link: CADisplayLink?

    func start() {
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { last = link.timestamp }
        guard last > 0 else { return }
        count += 1
        let took = link.timestamp - last
        longest = max(longest, took * 1000)
        if took > link.duration * 1.5 { late += 1 }
    }
}
