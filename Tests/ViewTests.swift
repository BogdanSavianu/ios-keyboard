import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// The keyboard's view, touched as iOS touches it. Runs inside the app, on a simulator or a phone.
@MainActor @Suite(.serialized) struct ViewTests {
    private final class Field: TextDocument {
        var text = ""
        var textBeforeInput: String? { text }
        var textAfterInput: String? { "" }
        func insert(_ value: String) { text += value }
        func deleteBackward(_ count: Int) { text.removeLast(min(count, text.count)) }
        func moveCursor(by offset: Int) {}
    }

    private final class Finger: UITouch {
        var at = CGPoint.zero
        var time = ProcessInfo.processInfo.systemUptime
        override func location(in view: UIView?) -> CGPoint { at }
        override var timestamp: TimeInterval { time }
    }

    private static func show(_ field: Field, width: Double, _ change: (inout Settings) -> Void = { _ in }) -> (UIWindow, KeyboardView) {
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
        view.frame.size.height = view.board.metrics.keysHeight
        view.layoutIfNeeded()
        view.board.sync(InputTraits(autocapitalization: .none))
        return (window, view)
    }

    private static func middle(_ name: String, in view: KeyboardView) -> CGPoint {
        let frame = view.board.grid.rows.joined().first { Theme.name(of: $0.key) == name }!.frame
        return CGPoint(x: frame.midX, y: frame.midY)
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
        let (_, view) = Self.show(Field(), width: 452) { $0.light.press = effect }
        let finger = Finger()
        finger.at = Self.middle("g", in: view)
        view.touchesBegan([finger], with: nil)
        // Known to the light before the touch returns, so its next picture shows it.
        #expect(view.lightIsPlaying)
        view.touchesEnded([finger], with: nil)
    }

    /// The phone unfolds and folds with a finger on a key: its letter comes once, and the next one is right.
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
    @Test(arguments: [(452.0, PressEffect.ripple, BackgroundEffect.off), (801, .ripple, .wave), (669, .heat, .rain)])
    func fastTypingStaysSmooth(width: Double, press: PressEffect, background: BackgroundEffect) async throws {
        let field = Field()
        let (window, view) = Self.show(field, width: width) { ($0.light.press, $0.light.background) = (press, background) }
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
        #expect(field.text == expected)
        times.sort()
        let share = times[Int(Double(times.count) * 0.95)]
        print(
            "MEASURED \(Int(width)) pt \(press.rawValue) over \(background.rawValue): touch half under "
                + String(format: "%.2f ms, 95 %% under %.2f ms, most %.2f ms; ", times[times.count / 2], share, times.last!)
                + "\(frames.late) of \(frames.count) frames late, longest \(String(format: "%.0f", frames.longest)) ms")
        #expect(share < 4)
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

    init(_ type: UIKeyboardType, dashes: UITextSmartDashesType = .default, content: UITextContentType? = nil, isSecure: Bool = false) {
        (keyboardType, smartDashesType, textContentType, isSecureTextEntry) = (type, dashes, content, isSecure)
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
