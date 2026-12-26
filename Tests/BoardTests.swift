import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// A case with holes for the light, and the knob beside the words.
extension ViewTests {
    @MainActor @Suite struct BoardTests {
        /// Day & Night with everything one can add to it.
        static func board(_ look: String = "night") -> Style {
            var style = Style.night
            style.mode = look == "day" ? .light : .dark
            style[holesInDark: look == "night"] = true
            (style.hasKnob, style.light.press) = (true, .ring)
            return style
        }

        private static func show(_ field: Field = Field(), _ look: String = "night", width: Double = 452, words: Bool = false, _ change: @escaping (inout Settings) -> Void = { _ in }) -> (UIWindow, KeyboardView) {
            ViewTests.show(field, width: width, words: words) {
                $0.keep(board(look))
                $0.wear(look)
                change(&$0)
            }
        }

        private static func middle(of knob: KnobView) -> CGPoint { knob.convert(knob.place, to: knob.window) }

        /// From the middle of the knob, straight.
        private static func drag(_ knob: KnobView, by way: CGVector) {
            let finger = Finger()
            finger.at = middle(of: knob)
            knob.touchesBegan([finger], with: nil)
            for _ in 0..<20 {
                finger.at.x += way.dx / 20
                finger.at.y += way.dy / 20
                knob.touchesMoved([finger], with: nil)
            }
            knob.touchesEnded([finger], with: nil)
        }

        /// Both are extras: Day & Night begins without.
        @Test(arguments: ["night", "day"]) func dayAndNightBeginsWithout(_ look: String) {
            let (window, view) = ViewTests.show(Field(), width: 452) { $0.wear(look) }
            #expect(view.shownHoles == nil && view.shownKnob == nil)
            window.isHidden = true
        }

        /// The shader and the pictures each find the holes by themselves: a light beside its hole would look like a printing mistake.
        @Test(arguments: [452.0, 669, 801], ["night", "day"]) func theLightIsInTheHoles(_ width: Double, _ look: String) throws {
            let (window, view) = Self.show(Field(), look, width: width)
            defer { window.isHidden = true }
            let holes = try #require(view.shownHoles)
            let middles = holes.parts.flatMap { holes.middles(in: $0) }
            #expect(middles.count > 1200)
            #expect(Set(middles.map { "\($0.x) \($0.y)" }).count == middles.count, "none is drawn twice")
            // No other one is a hole, and none is missing between the parts.
            #expect(holes.middles(in: CGRect(origin: .zero, size: holes.size)).count == middles.count)
            let inside = holes.plate.insetBy(dx: holes.plateRadius * 0.3, dy: holes.plateRadius * 0.3)
            #expect(middles.allSatisfy { !inside.contains($0) && CGRect(origin: .zero, size: holes.size).insetBy(dx: 3, dy: 3).contains($0) })
            let picture = try #require(view.light(pressed: "g", age: 0.45))
            let (wide, high) = (picture.width, picture.height)
            var dots = [UInt8](repeating: 0, count: wide * high * 4)
            CGContext(
                data: &dots, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.displayP3)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
            let scale = Double(wide) / holes.size.width
            func amount(_ point: CGPoint) -> Int {
                let (x, y) = (Int(point.x * scale), Int(point.y * scale))
                return x >= 0 && y >= 0 && x < wide && y < high ? Int(dots[(y * wide + x) * 4 + 3]) : 0
            }
            let lit = middles.filter { amount($0) > 60 }
            #expect(lit.count > middles.count / 2, "\(lit.count) of \(middles.count)")
            for middle in lit {
                // Halfway to the next one there is only what lies on the metal.
                #expect(amount(CGPoint(x: middle.x + Holes.pitch.width / 2, y: middle.y)) < amount(middle) / 2)
            }
        }

        /// The current goes on for some seconds after the last key, then everything is dark, and the pictures are let go of.
        @Test func theHolesGoDark() throws {
            let field = LightField(Self.board().light, on: Self.show().1.board.grid, lamps: [(20, -20), (300, -20)])
            let press = [Press(key: 5, time: 10, phase: 0)]
            #expect(field.beside(press, at: 11.5, background: 0).contains { $0.w > 0.02 })
            #expect(field.beside(press, at: 10 + field.pressDuration, background: 0).allSatisfy { $0.w < 0.001 })
            #expect(field.pressDuration < 8)
            #expect(field.light(press, at: 11.5, background: 0).allSatisfy { $0.w == 0 }, "the keys are as they are without holes")
        }

        /// Holes without light: the keys glow as before, nothing beside them does, and the words stay while the knob turns.
        @Test(arguments: ["night", "day"]) func theHolesCanStayDark(_ look: String) throws {
            func picture(lit: Bool, pressed: Bool) throws -> (whole: Data, above: Data) {
                let (window, view) = Self.show(Field(), look) {
                    var style = Self.board(look)
                    style.housing?.lightsHoles = lit
                    $0.keep(style)
                }
                defer { window.isHidden = true }
                #expect(view.shownHoles != nil)
                let picture = try #require(view.picture(pressed: pressed ? ["t"] : [], age: 0.35, scale: 2))
                let above = try #require(picture.cgImage?.cropping(to: CGRect(x: 0, y: 0, width: 904, height: 2 * Int(view.keysTop) - 8)))
                if !lit {
                    Self.drag(try #require(view.shownKnob), by: CGVector(dx: 0, dy: -30))
                    #expect(!view.bar.stepsAside && !view.lightIsPlaying)
                }
                return (try #require(picture.pngData()), try #require(UIImage(cgImage: above).pngData()))
            }
            let (still, dark) = try (picture(lit: false, pressed: false), picture(lit: false, pressed: true))
            #expect(still.above == dark.above && still.whole != dark.whole)
            #expect(try picture(lit: true, pressed: true).above != dark.above)
        }

        /// A word is read on metal, not on lights.
        @Test func theHolesCloseBehindAWord() async throws {
            let (window, view) = Self.show(words: true)
            for letter in ["s", "t"] { ViewTests.tap(letter, in: view) }
            try await Task.sleep(for: .milliseconds(200))
            for slot in view.bar.slots {
                let word = try #require(slot.suggestion?.text)
                let wide = NSString(string: word).size(withAttributes: [.font: UIFont.systemFont(ofSize: view.board.metrics.labelSize + 1)]).width
                #expect(slot.closedWidth > min(wide, slot.bounds.width - 10) + 18, "\(word)")
            }
            view.bar.show([], theme: Theme(.night), metrics: view.board.metrics)
            #expect(view.bar.slots.allSatisfy { $0.closedWidth == 0 })
            window.isHidden = true
        }

        /// While the knob turns nobody sees the words, so a finger there picks none. When they are back, it does.
        @Test func aWordThatSteppedAsideIsNotPicked() async throws {
            let field = Field()
            let (window, view) = Self.show(field, words: true)
            for letter in ["s", "t"] { ViewTests.tap(letter, in: view) }
            try await Task.sleep(for: .milliseconds(200))
            let slot = try #require(view.bar.slots.first { $0.choice != nil })
            func pick() {
                let finger = Finger()
                finger.at = CGPoint(x: slot.frame.midX, y: slot.frame.midY)
                view.bar.touchesBegan([finger], with: nil)
                view.bar.touchesEnded([finger], with: nil)
            }
            Self.drag(try #require(view.shownKnob), by: CGVector(dx: 0, dy: -30))
            pick()
            #expect(field.text == "st")
            view.bar.stepsAside = false
            pick()
            #expect(field.text != "st")
            window.isHidden = true
        }

        /// While a panel or the search is above the keys there are no holes under it, and none at all under the emoji.
        @Test func somethingElseAboveTheKeysClosesThem() throws {
            let (window, view) = Self.show()
            #expect(view.shownHoles?.isOpenAbove == true)
            ViewTests.tap("calculator tool", in: view)
            #expect(try !#require(view.shownHoles).isOpenAbove && view.shownKnob?.isHidden == true)
            view.board.open(nil)
            #expect(view.shownHoles?.isOpenAbove == true && view.shownKnob?.isHidden == false)
            view.board.showsEmoji = true
            #expect(view.shownHoles == nil)
            view.board.showsEmoji = false
            #expect(view.shownHoles != nil)
            window.isHidden = true
        }

        @Test(arguments: [452.0, 669, 801]) func theKnobTurnsAndTypesNothing(_ width: Double) throws {
            let field = Field()
            let (window, view) = Self.show(field, width: width)
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            var last = 0.0
            let turned = knob.turned
            knob.turned = { last = $0; turned($0, $1) }
            #expect(view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight / 2), with: nil) === knob)
            #expect(view.bar.slots.allSatisfy { $0.frame.maxX <= knob.frame.minX }, "the words make room")
            // The keys under it keep the bar's lower edge, as they do under a word.
            #expect(view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight - 1), with: nil) === view)
            let begin = knob.level
            Self.drag(knob, by: CGVector(dx: 0, dy: -40))
            #expect(knob.level > begin + 0.2 && last == knob.level, "up is louder")
            #expect(view.bar.stepsAside)
            Self.drag(knob, by: CGVector(dx: -400, dy: 0))
            #expect(knob.level == 0)
            Self.drag(knob, by: CGVector(dx: 60, dy: -400))
            #expect(knob.level == 1)
            // A tap turns it off, and back to where it was.
            Self.drag(knob, by: CGVector(dx: 0, dy: 60))
            let set = knob.level
            #expect(set > 0.3 && set < 0.8)
            Self.drag(knob, by: .zero)
            #expect(knob.level == 0 && last == 0)
            Self.drag(knob, by: .zero)
            #expect(knob.level == set && last == set)
            // One that slid away to a side where neither is louder was no tap.
            Self.drag(knob, by: CGVector(dx: -30, dy: -30))
            #expect(abs(knob.level - set) < 0.001)
            #expect(field.text == "")
            // Keys are typed while a finger holds it.
            let finger = Finger()
            knob.touchesBegan([finger], with: nil)
            ViewTests.tap("g", in: view)
            #expect(field.text == "g")
            // Every other look has none.
            view.board.settings.wear("taffy")
            view.setNeedsLayout()
            view.layoutIfNeeded()
            #expect(view.shownKnob == nil && view.shownHoles == nil)
        }

        /// Held, it is larger and away from the edge. A finger that lands on the small one goes around the large one: clockwise is louder.
        @Test(arguments: [452.0, 669, 801]) func aFingerGoesAroundTheLargeKnob(_ width: Double) throws {
            let (window, view) = Self.show(width: width)
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let large = try #require(knob.large)
            let middle = knob.convert(large.middle, to: knob.window)
            let small = Self.middle(of: knob)
            let distance = hypot(small.x - middle.x, small.y - middle.y)
            let finger = Finger()
            // From where it is to anywhere around it, the finger stays on the keyboard.
            #expect(large.middle.x + knob.frame.minX + distance < width && large.middle.y + distance < view.bounds.height)
            /// By half turns, clockwise, from the small knob on.
            func go(_ turns: Double) {
                func place(_ share: Double) -> CGPoint {
                    let angle = (-0.25 + turns * share) * .pi
                    return CGPoint(x: middle.x + cos(angle) * distance, y: middle.y + sin(angle) * distance)
                }
                finger.at = place(0)
                knob.touchesBegan([finger], with: nil)
                #expect(view.knobStage == nil || !knob.isLarge)
                for step in 1...90 {
                    finger.at = place(Double(step) / 90)
                    knob.touchesMoved([finger], with: nil)
                }
                #expect(knob.isLarge && view.knobStage?.knob.level == knob.level)
                knob.touchesEnded([finger], with: nil)
                #expect(!knob.isLarge)
            }
            // The finger can do it all, from silent to the loudest, in one go.
            knob.turn(to: 0)
            go(1.6)
            #expect(knob.level == 1)
            go(-0.5)
            #expect(knob.level < 0.75 && knob.level > 0.6, "\(knob.level)")
            go(0.3)
            #expect(knob.level < 0.97 && knob.level > 0.78, "\(knob.level)")
        }

        /// A tap is over before it grows. Held still it grows, and nothing changes. The keyboard is back in focus after that.
        @Test func aHeldKnobGrows() async throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let begin = knob.level
            Self.drag(knob, by: .zero)
            #expect(view.knobStage == nil && knob.level == 0)
            Self.drag(knob, by: .zero)
            let finger = Finger()
            finger.at = Self.middle(of: knob)
            knob.touchesBegan([finger], with: nil)
            try await Task.sleep(for: .milliseconds(400))
            #expect(knob.isLarge && view.knobStage?.superview === view)
            knob.touchesEnded([finger], with: nil)
            #expect(!knob.isLarge && knob.level == begin)
            // While it shrinks, the next touch is still for it, not for the word behind.
            #expect(view.knobStage != nil && view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight / 2), with: nil) === knob)
            try await Task.sleep(for: .milliseconds(900))
            #expect(view.knobStage == nil && knob.alpha == 1)
            // Nor does it stay when the keyboard goes away with a finger on it.
            knob.touchesBegan([finger], with: nil)
            try await Task.sleep(for: .milliseconds(300))
            view.leave()
            #expect(view.knobStage == nil && knob.alpha == 1 && !knob.isLarge)
            // Nor when the phone is folded meanwhile.
            view.come()
            knob.touchesBegan([finger], with: nil)
            finger.at.y -= 10
            knob.touchesMoved([finger], with: nil)
            #expect(view.knobStage != nil)
            view.frame.size.width = 669
            view.layoutIfNeeded()
            #expect(view.knobStage == nil && !knob.isLarge && !knob.isHeld)
        }

        /// In the app: an amount isn't lost by a tap or by VoiceOver when it is pale, and a choice goes on by one.
        @Test func aKnobOfTheAppKeepsItsAmount() throws {
            func tap(_ knob: KnobView) {
                let finger = Finger()
                knob.touchesBegan([finger], with: nil)
                knob.touchesEnded([finger], with: nil)
            }
            let (amount, choice) = (KnobView(), KnobView(stops: 5))
            var last: Double?
            for knob in [amount, choice] { knob.turned = { level, _ in last = level } }
            amount.turn(to: 0.6)
            tap(amount)
            #expect(amount.level == 0.6 && last == nil)
            choice.turn(to: 0.25)
            tap(choice)
            #expect(choice.level == 0.5 && last == 0.5)
            choice.turn(to: 1)
            tap(choice)
            #expect(choice.level == 0)
            choice.isPale = true
            choice.accessibilityIncrement()
            #expect(choice.level == 0 && choice.accessibilityTraits.contains(.notEnabled))
        }

        /// From the rim straight on, far past the knob: it goes on turning the way it began, and back.
        @Test func aFingerLeavesTheKnobInALine() throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let middle = Self.middle(of: knob)
            let finger = Finger()
            finger.at = CGPoint(x: middle.x - 14, y: middle.y)
            knob.touchesBegan([finger], with: nil)
            func go(_ way: Double) -> Double {
                for _ in 0..<40 {
                    finger.at.y += way / 40
                    knob.touchesMoved([finger], with: nil)
                }
                return knob.level
            }
            knob.turn(to: 0.2)
            let begin = knob.level
            let near = go(-40)
            #expect(near > begin + 0.1)
            let far = go(-50)
            #expect(far > near + 0.3)
            #expect(abs(go(50) - near) < 0.05)
            knob.touchesEnded([finger], with: nil)
        }

        /// Straight up or to the right is louder wherever a finger begins, also where going around that way would make it quieter.
        @Test(arguments: [0, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75], [12.0, 20, 30]) func aStraightLineIsLouderFromEverySide(_ from: Double, _ distance: Double) throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let middle = Self.middle(of: knob)
            for (way, sign) in [(CGVector(dx: 0, dy: -60), 1.0), (CGVector(dx: 60, dy: 0), 1), (CGVector(dx: 0, dy: 60), -1), (CGVector(dx: -60, dy: 0), -1)] {
                knob.turn(to: 0.5)
                let finger = Finger()
                let start = CGPoint(x: middle.x + cos(from * .pi) * distance, y: middle.y + sin(from * .pi) * distance)
                // Above the keyboard no finger lands on it.
                guard view.bounds.contains(view.convert(start, from: nil)) else { continue }
                finger.at = start
                knob.touchesBegan([finger], with: nil)
                for step in 1...30 {
                    finger.at = CGPoint(x: start.x + way.dx * Double(step) / 30, y: start.y + way.dy * Double(step) / 30)
                    knob.touchesMoved([finger], with: nil)
                }
                knob.touchesEnded([finger], with: nil)
                // Around the large knob it is finer than in a line.
                #expect((knob.level - 0.5) * sign > 0.07, "\(way): \(knob.level)")
            }
        }

        /// The knob, its dots and what closes the holes around it stay in the metal above the keys, and leave the screw and the edge alone.
        @Test(arguments: [452.0, 669, 801], ["night", "day"]) func theKnobStaysInItsRow(_ width: Double, _ look: String) throws {
            let (window, view) = Self.show(Field(), look, width: width) { $0.style.housing?.hasScrews = true }
            defer { window.isHidden = true }
            let (knob, holes) = (try #require(view.shownKnob), try #require(view.shownHoles))
            let (middle, reach) = (view.convert(knob.place, from: knob), KnobView.ring * KnobView.share(inRow: holes.plate.minY) + 1.2)
            #expect(middle.y - reach > 4 && middle.y + reach < holes.plate.minY - 4)
            #expect(middle.x + reach < width - 20)
            let closed = view.convert(knob.closed, from: knob)
            #expect(closed.height > 2 * reach && closed.minY >= 0 && closed.maxY <= holes.plate.minY)
            let screws = view.shownScrews
            #expect(screws.count == 2)
            for screw in screws {
                let near = CGPoint(x: min(max(middle.x, screw.minX), screw.maxX), y: min(max(middle.y, screw.minY), screw.maxY))
                // What closes the holes fades out from two points around the dots on, over five more.
                #expect(hypot(near.x - middle.x, near.y - middle.y) > reach + 2, "\(screw), \(middle), \(reach)")
            }
        }

        @Test func voiceOverTurnsTheKnob() throws {
            let (window, view) = Self.show()
            let knob = try #require((view.accessibilityElements ?? []).compactMap { $0 as? KnobView }.first)
            #expect(knob.accessibilityTraits == .adjustable && knob.accessibilityLabel == "Volume")
            let begin = knob.level
            knob.accessibilityIncrement()
            #expect(knob.level > begin && knob.accessibilityValue?.contains("%") == true)
            knob.accessibilityDecrement()
            #expect(abs(knob.level - begin) < 0.001)
            #expect(knob.accessibilityActivate() && knob.level == 0)
            // The buttons at the phone's side made it louder: that is read, and one step goes on from there.
            knob.asks = { 0.8 }
            #expect(knob.accessibilityValue?.contains("80") == true)
            knob.accessibilityIncrement()
            #expect(abs(knob.level - 0.8 - 1 / 16) < 0.001)
            window.isHidden = true
        }

        /// The keyboard goes while a finger turns the knob: nothing is lit any more.
        @Test func leavingLetsGoOfTheKnob() async throws {
            let (window, view) = Self.show()
            let knob = try #require(view.shownKnob)
            let finger = Finger()
            finger.at = Self.middle(of: knob)
            knob.touchesBegan([finger], with: nil)
            finger.at.y -= 40
            for _ in 0..<2 {
                finger.at.y -= 20
                knob.touchesMoved([finger], with: nil)
            }
            view.leave()
            #expect(!knob.isHeld && !view.lightIsPlaying)
            // Nor by one that lands while it goes.
            knob.touchesBegan([finger], with: nil)
            knob.touchesEnded([finger], with: nil)
            try await Task.sleep(for: .milliseconds(100))
            #expect(!view.lightIsPlaying)
            window.isHidden = true
        }

        /// What of a board takes how long, when the keyboard opens.
        @Test func aBoardIsDrawnQuickly() throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let (holes, housing) = (try #require(view.shownHoles), try #require(Self.board().housing))
            func time(_ what: () -> Void) -> String {
                let times = (0..<5).map { _ in
                    let start = CACurrentMediaTime()
                    what()
                    return CACurrentMediaTime() - start
                }
                return String(format: "%.1f", times.min()! * 1000)
            }
            var picture: CGImage?
            let metal = time { picture = Case.picture(housing, size: holes.size, around: nil, radius: holes.radius) }
            let pits = time { _ = Case.pictures(of: holes, in: housing.color, scale: 3) }
            let cover = time { _ = Case.cover(from: picture, of: holes.size, top: 0, height: 45, core: CGSize(width: 24, height: 25), soft: 11) }
            let knob = time { KnobView().show(KnobView.Place(middle: CGPoint(x: 30, y: 25), share: 1), on: housing.color, light: LightSettings(), closes: nil, scale: 3) }
            print("MEASURED a board: metal \(metal) ms, holes \(pits), one cover \(cover), knob \(knob)")
        }

        /// Apple's view for the volume is found. The simulator has no slider in it, so there the knob only turns: whether a phone gets louder
        /// only a phone can tell.
        @Test func theKnobTurnsWithoutAVolume() async throws {
            let (window, view) = Self.show()
            let before = view.subviews.count
            view.movesVolume = true
            await SystemVolume.load()
            let start = CACurrentMediaTime()
            await view.findVolume()
            print("MEASURED the volume is found in \(Int((CACurrentMediaTime() - start) * 1000) - 200) ms")
            #expect(view.subviews.count == before + 1)
            let knob = try #require(view.shownKnob)
            Self.drag(knob, by: CGVector(dx: 0, dy: -30))
            #expect(knob.level > 0.6)
            // It goes with the knob.
            view.board.settings.style.hasKnob = false
            view.setNeedsLayout()
            view.layoutIfNeeded()
            #expect(view.shownKnob == nil && view.subviews.count == before - 1)
            window.isHidden = true
        }
    }
}
