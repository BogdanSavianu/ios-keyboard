import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// Pictures of the keyboard to look at: Tools/look <simulator id> <folder>.
/// Inside the other suite, so that they wait for each other: some of those measure time.
extension ViewTests {
    @MainActor @Suite struct LookTests {
        private nonisolated static let folder = ProcessInfo.processInfo.environment["LOOK_DIR"]

        private struct Look {
            var name: String
            var width = 452.0
            var isShort = false
            /// Seconds after "g" was pressed.
            var moments: [Double] = []
            var change: (inout Settings) -> Void = { _ in }
        }

        @Test(.enabled(if: folder != nil)) func draw() throws {
            let folder = try #require(Self.folder)
            func light(_ settings: inout Settings) { settings.wear("day") }
            func dark(_ settings: inout Settings) { settings.wear("night") }
            let moments = [0.008, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4]
            let looks = [
                Look(name: "dark", moments: moments, change: dark), Look(name: "light", moments: moments, change: light),
                Look(name: "ring-dark", moments: moments) { dark(&$0); $0.style.light.press = .ring; $0.spaceText = "Hello" },
                Look(name: "ring-dark-cool", moments: moments) { dark(&$0); $0.style.light.press = .ring; $0.style.light.palette = .cool },
                Look(name: "ring-light-cool", moments: moments) { light(&$0); $0.style.light.press = .ring; $0.style.light.palette = .cool },
                Look(name: "ring-light", moments: moments) { light(&$0); $0.style.light.press = .ring; $0.spaceText = "Hello" },
                Look(name: "ring-light-accents", moments: moments) {
                    light(&$0); $0.style.light.press = .ring; $0.accents(); $0.spaceText = "mechanical"
                },
                Look(name: "open", width: 669, change: dark), Look(name: "turned", width: 801, change: dark),
                Look(name: "turned-light", width: 801, change: light),
                Look(name: "dark-solid") { dark(&$0); $0.style.material = .solid }, Look(name: "light-solid") { light(&$0); $0.style.material = .solid },
                Look(name: "dark-clear") { dark(&$0); $0.style.material = .clear }, Look(name: "light-clear") { light(&$0); $0.style.material = .clear },
                Look(name: "dark-accents") { dark(&$0); $0.accents() }, Look(name: "light-accents") { light(&$0); $0.accents() },
                Look(name: "dark-wave") { dark(&$0); $0.style.light.background = .wave }, Look(name: "light-wave") { light(&$0); $0.style.light.background = .wave },
            ]
            for look in looks {
                var settings = Settings()
                settings.capitalizes = false
                look.change(&settings)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.allowsBar = false
                view.frame = CGRect(x: 0, y: 0, width: look.width, height: 200)
                view.layoutIfNeeded()
                view.frame.size.height = view.board.metrics.keysHeight
                var pictures = [view.picture()]
                let word = ["c", "h", "o", "w"]
                for age in look.moments { pictures.append(view.picture(pressed: ["g"], age: age)) }
                if ["dark", "light"].contains(look.name) {
                    for name in ["i", "a"] {
                        let frame = view.board.grid.rows.joined().first { $0.key.label == name }!.frame
                        view.board.fingers.land(1, x: frame.midX, y: frame.midY, at: 1)
                        view.board.fingers.tick(2)
                        pictures.append(view.picture())
                        view.board.fingers.lift(1, x: frame.midX, y: frame.midY, at: 2.1)
                    }
                }
                pictures.append(view.picture(pressed: word, apart: 0.12, age: 0.03))
                for (place, picture) in pictures.enumerated() {
                    let data = try #require(picture?.pngData())
                    try data.write(to: URL(filePath: "\(folder)/\(look.name)-\(place).png"))
                }
            }
        }

        /// Every look, at rest and with a key pressed: Tools/look <simulator id> <folder> drawStyles.
        @Test(.enabled(if: folder != nil)) func drawStyles() throws {
            let folder = try #require(Self.folder)
            let wanted = ProcessInfo.processInfo.environment["LOOK_STYLES"]?.split(separator: ",").map(String.init)
            for style in Style.made where wanted?.contains(style.id) ?? true {
                for (name, width) in [("folded", 452.0), ("open", 669), ("turned", 801)] + (style.hasModes ? [("light", 452)] : []) {
                    var settings = Settings()
                    settings.capitalizes = false
                    settings.look = style.id
                    let view = KeyboardView(document: Nowhere(), settings: settings)
                    view.overrideUserInterfaceStyle = name == "light" ? .light : .dark
                    view.updateTraitsIfNeeded()
                    view.samples = ["i", "and", "the"].map { Suggestion($0, .candidate) }
                    view.frame = CGRect(x: 0, y: 0, width: width, height: 200)
                    view.layoutIfNeeded()
                    view.fitItsKeys()
                    var pictures = [view.picture(scale: 2)]
                    if name == "folded" {
                        pictures += [view.picture(pressed: ["g"], age: 0.13, scale: 2)]
                        // With the least margin a case has nothing left at the sides, with the most a lot.
                        for margin in [2.0, 0] {
                            settings.style.spacing = Spacing(margin: margin, gaps: margin / 2)
                            view.board.settings = settings
                            view.setNeedsLayout()
                            view.fitItsKeys()
                            pictures += [view.picture(scale: 2)]
                        }
                        ViewTests.tap("shift", in: view)
                        pictures += [view.picture(scale: 2)]
                    }
                    for (place, picture) in pictures.enumerated() {
                        try #require(picture?.pngData()).write(to: URL(filePath: "\(folder)/style-\(style.id)-\(name)-\(place).png"))
                    }
                }
            }
        }

        /// The open phone's halves, wide to compact: Tools/look <simulator id> <folder> drawHalves.
        @Test(.enabled(if: folder != nil)) func drawHalves() throws {
            let folder = try #require(Self.folder)
            for (place, compact) in [0, 0.5, 1].enumerated() {
                var settings = Settings()
                (settings.compact, settings.capitalizes) = (compact, false)
                settings.tools = [.split, .calculator, .clipboard, .undo, .close]
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.overrideUserInterfaceStyle = .dark
                view.updateTraitsIfNeeded()
                view.samples = [Suggestion("flo", .literal), Suggestion("flows", .correction), Suggestion("flower", .candidate)]
                view.frame = CGRect(x: 0, y: 0, width: 801, height: 200)
                view.layoutIfNeeded()
                view.fitItsKeys()
                try #require(view.picture()?.pngData()).write(to: URL(filePath: "\(folder)/halves-\(place).png"))
            }
        }

        /// Day & Night on a board of metal, with holes and a knob: Tools/look <simulator id> <folder> drawBoards.
        @Test(.enabled(if: folder != nil)) func drawBoards() throws {
            let folder = try #require(Self.folder)
            func draw(_ look: String, _ name: String, width: Double = 452, _ change: (inout Style) -> Void = { _ in }, _ take: (KeyboardView) -> [UIImage?]) throws {
                var settings = Settings()
                settings.capitalizes = false
                settings.wear(look)
                settings.style.light.press = .ring
                settings.style[holesInDark: look == "night"] = true
                settings.style.hasKnob = true
                change(&settings.style)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.overrideUserInterfaceStyle = look == "day" ? .light : .dark
                view.updateTraitsIfNeeded()
                view.samples = [Suggestion("flo", .literal), Suggestion("flows", .correction), Suggestion("flower", .candidate)]
                view.frame = CGRect(x: 0, y: 0, width: width, height: 200)
                view.layoutIfNeeded()
                view.fitItsKeys()
                for (place, picture) in take(view).enumerated() {
                    try #require(picture?.pngData()).write(to: URL(filePath: "\(folder)/board-\(look)-\(name)-\(place).png"))
                }
            }
            for look in ["night", "day"] {
                try draw(look, "holes") { view in
                    [view.picture()] + [0.1, 0.3, 0.6, 1.2].map { view.picture(pressed: ["h", "e"], apart: 0.2, age: $0, phase: 0.55) } + [view.picture(level: 0.7)]
                }
                try draw(look, "plain", { $0.housing?.hasHoles = false }) { [$0.picture(), $0.picture(pressed: ["g"], age: 0.13)] }
                try draw(look, "knob", { $0.housing = nil }) { [$0.picture()] }
                for margin in [0, 2.0] { try draw(look, "margin\(Int(margin))", { $0.spacing.margin = margin }) { [$0.picture(pressed: ["g"], age: 0.3)] } }
                for (name, width) in [("open", 669.0), ("turned", 801)] { try draw(look, name, width: width) { [$0.picture(pressed: ["g"], age: 0.3)] } }
            }
        }

        /// Artisan keys in every look: Tools/look <simulator id> <folder> drawArtisans.
        @Test(.enabled(if: folder != nil)) func drawArtisans() throws {
            let folder = try #require(Self.folder)
            let wanted = ProcessInfo.processInfo.environment["LOOK_STYLES"]?.split(separator: ",").map(String.init)
            for style in Style.made where style.takesArtisans && wanted?.contains(style.id) ?? true {
                for (name, width, artisans) in [
                    ("folded", 452.0, Self.everywhere), ("open", 669, Self.everywhere), ("turned", 801, Self.everywhere),
                    ("food", 452, Self.foods), ("food-turned", 801, Self.foods),
                ] {
                    var settings = Settings()
                    settings.capitalizes = false
                    settings.wear(style.id)
                    settings.style.artisans = artisans
                    settings.style.light.press = .ring
                    let view = KeyboardView(document: Nowhere(), settings: settings)
                    view.overrideUserInterfaceStyle = .dark
                    view.frame = CGRect(x: 0, y: 0, width: width, height: 200)
                    view.layoutIfNeeded()
                    view.fitItsKeys()
                    var pictures = [view.picture(scale: 3)]
                    if name == "folded" { pictures += [view.picture(pressed: ["g"], age: 0.13, scale: 3)] }
                    for (place, picture) in pictures.enumerated() {
                        try #require(picture?.pngData()).write(to: URL(filePath: "\(folder)/artisans-\(style.id)-\(name)-\(place).png"))
                    }
                }
            }
        }

        /// One of each, on letters and on wider keys.
        private static let everywhere: [String: Artisan] = [
            "q": .coral, "t": .fireCoral, "p": .firefly, "d": .river, "h": .dusk, "l": .dragon, "v": .violetRiver, "b": .sunsetCoral, "m": .blueRiver,
            "shift": .sunsetCoral, "delete": .river, "return": .dusk, "layer": .firefly, "space": .dragon, "emoji": .coral, "calculator tool": .violetRiver, "close tool": .fireCoral,
        ]

        /// All that is food, on narrow and on long keys.
        private static let foods: [String: Artisan] = [
            "q": .burger, "e": .citrus, "t": .donut, "u": .watermelon, "o": .pizza, "p": .avocado, "a": .sushi, "d": .waffle, "g": .pie, "j": .cake, "l": .hotdog,
            "x": .iceCream, "v": .citrus, "n": .burger, "shift": .donut, "delete": .watermelon, "return": .cake, "layer": .pizza, "space": .sushi, "emoji": .avocado,
        ]

        @Test func everyArtisanHasItsPictures() throws {
            for artisan in Artisan.allCases {
                #expect(artisan.widths.allSatisfy { abs(artisan.picture(for: $0) - $0) < 0.001 })
                for width in artisan.widths {
                    let picture = try #require(ArtisanPicture.made(artisan, ratio: width), "\(artisan) \(width)")
                    #expect(Self.stretch(picture, to: width) < 1.01, "\(artisan) \(width)")
                    // As large as a key is drawn, at three dots a point. Where there are such long ones, keys are low.
                    #expect(picture.height >= (width > 6 ? 220 : 280))
                    let corner = try #require(picture.cropping(to: CGRect(x: 0, y: 0, width: 4, height: 4)))
                    #expect(Self.solid(corner) == 0, "\(artisan) \(width): the keys around it show")
                }
            }
        }

        /// By how much a picture has to be stretched for a key.
        private static func stretch(_ picture: CGImage, to ratio: Double) -> Double {
            let room = Artisan.room
            return exp(abs(log(Double(picture.width) / Double(picture.height) / (ratio + 2 * room.beside) * (1 + room.above + room.below))))
        }

        /// Keys of any width: the picture is cut or pulled to theirs, its ends stay, and there is no hole in it.
        @Test func anArtisanGetsLongerInsteadOfWider() throws {
            for artisan in Artisan.allCases {
                // From a letter of the split keyboard to an action key alone in its row.
                for ratio in [0.57, 0.65, 0.76, 0.86, 0.9, 0.95, 1.02, 1.1, 1.16, 1.31, 1.45, 1.56, 1.79, 2.09, 2.54, 2.85, 3.6, 4.64, 5.9, 7.68, 9.46, 11.06, 14, 18.5, 24] {
                    let picture = try #require(ArtisanPicture.made(artisan, ratio: ratio))
                    // The nearest picture may be a little off, and what is cut or pulled is not.
                    #expect(Self.stretch(picture, to: ratio) < Artisan.little + 0.002, "\(artisan) \(ratio)")
                    let middle = CGRect(x: picture.height / 5, y: picture.height / 2, width: picture.width - picture.height * 2 / 5, height: 8)
                    // Slices of fruit lie beside each other, with the keyboard between them.
                    #expect(try Self.solid(#require(picture.cropping(to: middle))) > (artisan == .citrus ? 0.9 : 0.995), "\(artisan) \(ratio)")
                    let whole = try #require(ArtisanPicture.made(artisan, ratio: artisan.picture(for: ratio)))
                    let end = whole.height / 5
                    for (x, other) in [(0, 0), (picture.width - end, whole.width - end)] where picture.height == whole.height && picture.width != whole.width {
                        let (one, two) = try (
                            #require(picture.cropping(to: CGRect(x: x, y: 0, width: end, height: whole.height))),
                            #require(whole.cropping(to: CGRect(x: other, y: 0, width: end, height: whole.height))))
                        #expect(abs(Self.solid(one) - Self.solid(two)) < 0.002, "\(artisan) \(ratio)")
                    }
                }
            }
        }

        /// How much of a picture hides what is behind it, 0 to 1.
        private static func solid(_ picture: CGImage) -> Double {
            var dots = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
            dots.withUnsafeMutableBytes {
                CGContext(
                    data: $0.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            }
            return stride(from: 3, to: dots.count, by: 4).reduce(0) { $0 + Double(dots[$1]) } / Double(255 * picture.width * picture.height)
        }

        /// Chosen before, or for another shape of the keys: the Typewriter shows none of them.
        @Test func theTypewriterHasNoArtisans() throws {
            func picture(_ artisans: [String: Artisan], _ form: KeyForm) throws -> Data {
                var settings = Settings()
                settings.wear("typewriter")
                (settings.style.artisans, settings.style.form) = (artisans, form)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: 452, height: 330)
                return try #require(view.picture(scale: 1)?.pngData())
            }
            #expect(try picture(Self.everywhere, .circle) == picture([:], .circle))
            #expect(try picture(Self.everywhere, .round) != picture([:], .round))
        }

        /// An artisan key is a picture on the same key: it types what the key did, and VoiceOver says so.
        @Test(arguments: ["night", "taffy", "confetti"]) func artisanKeysType(_ look: String) throws {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: 452) {
                $0.wear(look)
                ($0.suggests, $0.corrects, $0.capitalizes) = (false, false, false)
                $0.style.artisans = Self.everywhere
            }
            defer { window.isHidden = true }
            for letter in ["q", "p", "h", "v"] { ViewTests.tap(letter, in: view) }
            ViewTests.tap("delete", in: view)
            #expect(field.text == "qph")
            let names = view.accessibilityElements?.compactMap { ($0 as? UIAccessibilityElement)?.accessibilityLabel } ?? []
            #expect(names.contains("q") && names.contains("Shift") && names.contains("Return"), "\(names)")
        }

        /// No letter, no number and no word of one's own is on an artisan key, by day or by night.
        @Test(arguments: ["night", "day", "gelato"]) func anArtisanKeyHasNoText(_ look: String) throws {
            func shown(_ text: String, _ artisans: [String: Artisan]) throws -> (prints: [String: Print], picture: Data) {
                var settings = Settings()
                settings.wear(look)
                (settings.spaceText, settings.style.artisans) = (text, artisans)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: 452, height: 330)
                let picture = try #require(view.picture(scale: 1)?.pngData())
                return (try Dictionary(uniqueKeysWithValues: ["space", "q", "shift", "a"].map { ($0, try #require(view.shownCap($0)).print) }), picture)
            }
            let artisans: [String: Artisan] = ["space": .dragon, "q": .coral, "shift": .dusk]
            let (usual, made) = try (shown("home", [:]), shown("home", artisans))
            for name in artisans.keys {
                let (before, after) = try (#require(usual.prints[name]), #require(made.prints[name]))
                #expect(!before.isEmpty && after.isEmpty && after.small == nil, "\(name)")
            }
            #expect(usual.prints["q"]?.small != nil && made.prints["a"] == usual.prints["a"])
            #expect(try made.picture == shown("", artisans).picture)
        }

        /// A case moves the keys down, and the picture of a key may be larger than the key: a tap still lands on the right one.
        @Test(arguments: Style.made.map(\.id), [452.0, 669, 801]) func everyKeyTakesItsTaps(_ look: String, _ width: Double) throws {
            for suggests in [true, false] {
                let field = Field()
                let (window, view) = ViewTests.show(field, width: width) {
                    $0.wear(look)
                    ($0.suggests, $0.corrects) = (suggests, false)
                }
                let bottom = try #require(view.board.grid.rows.last?.first?.frame)
                #expect(view.keysTop + bottom.y + bottom.height < view.wholeHeight)
                var expected = ""
                for (key, frame) in view.board.grid.rows.joined() {
                    guard case .character(let letter) = key.action, letter.count == 1 else { continue }
                    for (x, y) in [(0.5, 0.5), (0.2, 0.25), (0.8, 0.8)] {
                        let finger = Finger()
                        finger.at = CGPoint(x: frame.x + frame.width * x, y: view.keysTop + frame.y + frame.height * y)
                        view.touchesBegan([finger], with: nil)
                        view.touchesEnded([finger], with: nil)
                        expected += letter
                    }
                }
                #expect(field.text == expected && expected.count >= 78, "\(look)")
                // Under the last row there is nothing but the case.
                #expect(view.hitTest(CGPoint(x: width / 2, y: view.wholeHeight - 1), with: nil) != nil)
                window.isHidden = true
            }
        }

        /// The edge of a case is as wide under the keys as beside them, with any margin, and never gone.
        @Test(arguments: Style.made.filter { $0.housing != nil }.map(\.id), [452.0, 528, 669, 801]) func aCaseIsEvenAroundTheKeys(_ look: String, _ width: Double) {
            for margin in [0, 0.5, 1, 1.5, 2] {
                let (window, view) = ViewTests.show(Field(), width: width) {
                    $0.wear(look)
                    $0.style.spacing.margin = margin
                }
                let style = view.board.settings.style
                let frames = view.board.grid.rows.joined().map(\.frame)
                let narrowest = frames.map(\.width).min() ?? 0
                let drawn = frames.map { style.form.drawn($0, view.board.metrics, narrowest: narrowest) }
                let beside = drawn.map(\.x).min() ?? 0
                let other = width - (drawn.map { $0.x + $0.width }.max() ?? 0)
                let below = view.wholeHeight - view.keysTop - (drawn.map { $0.y + $0.height }.max() ?? 0)
                #expect(abs(beside - below) <= 0.51 && abs(beside - other) <= 0.51, "\(look) \(width) margin \(margin): \(beside), \(other), \(below)")
                #expect(beside >= 7, "\(look) \(width) margin \(margin): \(beside)")
                window.isHidden = true
            }
        }

        /// It was dark on the dark blue space bar of Taffy, and gone beside somebody's own word and on flat keys.
        @Test func theSmileIsSeen() throws {
            func space(_ look: String, _ form: KeyForm, _ cap: Tint, _ text: String, smiles: Bool) throws -> CGImage {
                var settings = Settings()
                settings.wear(look)
                settings.style.housing?.smiles = smiles
                (settings.style.form, settings.spaceText) = (form, text)
                settings.style.color("space", KeyColors(cap: cap, legend: Theme.ink(on: cap, usual: .white)))
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: 452, height: 330)
                view.layoutIfNeeded()
                var caps = Caps()
                let cap = try #require(view.shownCap("space"))
                let picture = caps.blank(of: cap)
                return try #require(picture)
            }
            for (form, cap) in [(KeyForm.round, Tint(0x12405F)), (.round, Tint(0x9BBDE2)), (.flat, Tint(0x222128)), (.flat, .white), (.circle, Tint(0x1B1B1C)), (.low, Tint(0x808080))] {
                for text in ["", "home"] {
                    let (plain, smiling) = try (space("taffy", form, cap, text, smiles: false), space("taffy", form, cap, text, smiles: true))
                    var (most, seen) = (1.0, 0)
                    let (before, after) = (try Self.tints(plain), try Self.tints(smiling))
                    for (a, b) in zip(before, after) where a != b {
                        most = max(most, a.contrast(with: b))
                        if a.contrast(with: b) >= 2.2 { seen += 1 }
                    }
                    #expect(seen > 200, "\(form) \(cap) \(text): \(seen) dots, \(most)")
                }
            }
        }

        /// Gelato's case follows the phone, and an app that asks for a dark keyboard.
        @Test func aCaseIsDarkInTheDark() throws {
            func color(_ look: String, phone: UIUserInterfaceStyle, app: Bool) throws -> Tint {
                var settings = Settings()
                settings.wear(look)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.overrideUserInterfaceStyle = phone
                view.updateTraitsIfNeeded()
                view.hostIsDark = app
                view.frame = CGRect(x: 0, y: 0, width: 452, height: 330)
                let picture = try #require(view.picture(scale: 1)?.cgImage)
                // On the case, over the first key and beside the words.
                return try Self.tints(picture)[picture.width * 30 + 8]
            }
            #expect(try color("gelato", phone: .light, app: false).luminance > 0.7)
            #expect(try color("gelato", phone: .dark, app: false).luminance < 0.08)
            #expect(try color("gelato", phone: .light, app: true).luminance < 0.08)
            #expect(try color("taffy", phone: .light, app: false) == color("taffy", phone: .dark, app: false))
        }

        private static func tints(_ picture: CGImage) throws -> [Tint] {
            var bytes = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
            let context = try #require(CGContext(
                data: &bytes, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            return stride(from: 0, to: bytes.count, by: 4).map { Tint(Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255) }
        }

        /// The app asks for a dark keyboard while a letter is held, and the other look has a case.
        @Test func aLookThatChangesUnderAFingerKeepsTheLetter() {
            let field = Field()
            let (window, view) = ViewTests.show(field, width: 452) {
                ($0.look, $0.lightLook, $0.suggests) = ("taffy", "night", false)
                // Its keys are elsewhere too, by more than half of one.
                var other = Style.night
                other.spacing = Spacing(margin: 2, gaps: 1)
                $0.keep(other)
            }
            view.overrideUserInterfaceStyle = .light
            view.updateTraitsIfNeeded()
            view.layoutIfNeeded()
            var expected = ""
            for (turn, letter) in ["t", "y", "o", "q"].enumerated() {
                let finger = Finger()
                finger.at = ViewTests.middle(letter, in: view)
                view.touchesBegan([finger], with: nil)
                let (top, side) = (view.keysTop, view.board.metrics.sideInset)
                view.hostIsDark = turn.isMultiple(of: 2)
                view.layoutIfNeeded()
                #expect(view.keysTop != top && view.board.metrics.sideInset != side)
                // The thumb rolls down a little, as it does.
                finger.at.y += 12
                view.touchesMoved([finger], with: nil)
                view.touchesEnded([finger], with: nil)
                expected += letter
                #expect(field.text == expected)
            }
            window.isHidden = true
        }

        /// Small letters, and capitals with shift, in every look, unless the user wants capitals always.
        @Test func everyLookShowsWhatIsTyped() {
            for var style in Style.made {
                func printed(_ letter: String) -> KeyFace.Content {
                    Print(KeyFace(content: .letter(letter)), letterSize: 25, labelSize: 16, top: CGSize(width: 30, height: 40), style: style).content
                }
                #expect(printed("q") == .letter("q") && printed("Q") == .letter("Q"), "\(style.id)")
                style.alwaysCapitals = true
                #expect(printed("q") == .letter("Q"), "\(style.id)")
            }
        }

        /// What the pictures of a look take, with the numbers' keys, both sizes of letters and 16 different artisan keys, which are
        /// about 2 MB of it: iOS ends a keyboard that takes too much.
        @Test(arguments: [452.0, 669]) func noLookTakesMuchMemory(_ width: Double) async throws {
            var report: [String] = []
            for (style, name) in Style.made.map({ ($0, $0.id) }) + [(BoardTests.board(), "night on a board")] {
                let (window, view) = ViewTests.show(Field(), width: width) {
                    $0.keep(style)
                    $0.wear(style.id)
                    $0.style.artisans = Self.everywhere
                }
                for _ in 0..<2 {
                    try await Task.sleep(for: .seconds(0.6))
                    ViewTests.tap("layer", in: view)
                }
                try await Task.sleep(for: .seconds(0.6))
                let each = Double(view.pictureBytes) / 1_048_576
                report.append("\(name) \(String(format: "%.1f", each)) MB")
                #expect(each > 1 && each < 18, "\(name)")
                window.isHidden = true
            }
            print("MEASURED \(Int(width)) pt pictures: " + report.joined(separator: ", "))
        }

        /// How long a look takes to be drawn when the keyboard opens, and when another one takes its place: every key anew.
        @Test func anotherLookOpensAtOnce() {
            var report: [String] = []
            var decorated = Style.made[2].copy(named: "\(Style.made[2].name) with \(Self.everywhere.count) artisans")
            decorated.artisans = Self.everywhere
            var board = BoardTests.board().copy(named: "Night on a board")
            board.id = "board"
            let looks = Style.made + [decorated, board]
            for (style, next) in zip(looks, looks.dropFirst() + looks.prefix(1)) {
                var settings = Settings()
                for look in [style, next] { settings.keep(look) }
                settings.wear(style.id)
                var (opened, changed): ([Double], [Double]) = ([], [])
                for _ in 0..<3 {
                    let view = KeyboardView(document: Nowhere(), settings: settings)
                    view.frame = CGRect(x: 0, y: 0, width: 452, height: 330)
                    var start = CACurrentMediaTime()
                    view.layoutIfNeeded()
                    opened.append(CACurrentMediaTime() - start)
                    var other = settings
                    other.wear(next.id)
                    start = CACurrentMediaTime()
                    view.board.settings = other
                    view.setNeedsLayout()
                    view.layoutIfNeeded()
                    changed.append(CACurrentMediaTime() - start)
                }
                let (first, change) = (opened.min() ?? 0, changed.min() ?? 0)
                func ms(_ time: Double) -> Int { Int((time * 1000).rounded()) }
                report.append("\(style.name): opens in \(ms(first)) ms, the first time \(ms(opened[0])), then \(next.name) in \(ms(change))")
                #expect(first < 0.15 && change < 0.15, "\(style.name)")
            }
            print("MEASURED " + report.joined(separator: "\nMEASURED "))
        }

        /// The emoji, and the keys looking for one: Tools/look.
        @Test(.enabled(if: folder != nil)) func drawEmoji() throws {
            let folder = try #require(Self.folder)
            for (name, width, height, look) in [
                ("folded-dark", 452.0, 271.0, "night"), ("folded-light", 452, 271, "day"), ("open-dark", 669, 285, "night"),
                ("turned-light", 801, 251, "day"), ("folded-taffy", 452, 290, "taffy"), ("folded-gelato", 452, 282, "gelato"),
            ] {
                var settings = Settings()
                settings.capitalizes = false
                settings.wear(look)
                let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
                let window = UIWindow(windowScene: scene)
                window.overrideUserInterfaceStyle = look == "day" ? .light : .dark
                window.rootViewController = UIViewController()
                window.isHidden = false
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: width, height: height)
                // About what iOS draws behind a keyboard.
                let ground = UIView(frame: view.frame)
                ground.backgroundColor = look != "day" ? UIColor(white: 0.13, alpha: 1) : UIColor(red: 0.85, green: 0.86, blue: 0.88, alpha: 1)
                ground.addSubview(view)
                window.rootViewController!.view.addSubview(ground)
                view.offersStickers = true
                view.come()
                view.layoutIfNeeded()
                func save(_ moment: String) throws {
                    for bar in view.subviews { (bar as? EmojiSearchBar)?.look() }
                    view.layoutIfNeeded()
                    CATransaction.flush()
                    let picture = UIGraphicsImageRenderer(bounds: ground.bounds).image { _ in ground.drawHierarchy(in: ground.bounds, afterScreenUpdates: true) }
                    try #require(picture.pngData()).write(to: URL(filePath: "\(folder)/emoji-\(name)-\(moment).png"))
                }
                view.board.showsEmoji = true
                try save("all")
                view.board.searchEmoji(true)
                try save("search")
                for letter in "inima" { ViewTests.tap(String(letter), in: view) }
                try save("inima")
                window.isHidden = true
            }
        }

        /// One press of "i", under the suggestions, a picture for each of 60 or 120 a second: Tools/film. The simulator shows only about 40 a second, so
        /// a recording of its screen says nothing about how the light flows.
        @Test(.enabled(if: ProcessInfo.processInfo.environment["FILM_DIR"] != nil)) func film() throws {
            let environment = ProcessInfo.processInfo.environment
            let (folder, rate) = (try #require(environment["FILM_DIR"]), Double(environment["FILM_RATE"] ?? "") ?? 60)
            var settings = Settings()
            settings.capitalizes = false
            settings.wear(environment["FILM_LOOK"] ?? "night")
            settings.style.light.press = .ring
            settings.style.light.palette = environment["FILM_COLORS"].flatMap(Palette.init) ?? .spectrum
            let view = KeyboardView(document: Nowhere(), settings: settings)
            view.frame = CGRect(x: 0, y: 0, width: 452, height: 200)
            view.layoutIfNeeded()
            view.frame.size.height = view.wholeHeight
            for step in 0..<Int(rate * 0.95) {
                let data = try #require(view.picture(pressed: ["i"], age: Double(step) / rate, phase: 0.62, scale: 2)?.pngData())
                try data.write(to: URL(filePath: "\(folder)/\(String(format: "%03d", step)).png"))
            }
        }

        /// The contrast test in the model works with numbers; this looks at the drawn letter and the key around it, in the brightest
        /// moment of a press.
        @Test(arguments: Settings.Material.allCases) func aLitLetterIsReadable(_ material: Settings.Material) throws {
            for appearance in ["night", "day"] {
                var settings = Settings()
                settings.capitalizes = false
                settings.wear(appearance)
                (settings.style.material, settings.style.light.strength) = (material, 1)
                // Ripple on the key pressed, and the ring on the key beside it, in four parts of the wheel.
                let moments = [(PressEffect.ripple, "h", 0.0, 0.0)] + [0, 0.25, 0.5, 0.75].map { (PressEffect.ring, "g", 0.085, $0) }
                for (palette, moment) in Palette.allCases.flatMap({ palette in moments.map { (palette, $0) } }) {
                    let (press, pressed, age, phase) = moment
                    (settings.style.light.palette, settings.style.light.press) = (palette, press)
                    let view = KeyboardView(document: Nowhere(), settings: settings)
                    view.allowsBar = false
                    view.frame = CGRect(x: 0, y: 0, width: 452, height: 224)
                    let picture = try #require(view.picture(pressed: [pressed], age: age, phase: phase, scale: 2)?.cgImage)
                    let key = view.board.grid.rows.joined().first { $0.key.label == "h" }!.frame
                    // The top of the key: its middle has the letter, its corners do not.
                    let print = Self.luminances(picture, CGRect(x: key.midX - 7, y: key.midY - 12, width: 14, height: 20), scale: 2)
                    let cap = Self.luminances(picture, CGRect(x: key.x + 6, y: key.y + 6, width: 5, height: 8), scale: 2)
                    let isDark = appearance == "night"
                    let letter = isDark ? print[print.count * 97 / 100] : print[print.count * 3 / 100]
                    let around = cap[cap.count / 2]
                    let contrast = (max(letter, around) + 0.05) / (min(letter, around) + 0.05)
                    #expect(contrast >= 4.5, "\(appearance) \(material) \(palette) \(press) \(phase): \(contrast)")
                }
            }
        }

        /// The suggestions are above the plate the keys stand on, and no light falls on them.
        @Test(arguments: PressEffect.allCases.filter { $0 != .off }) func noLightAboveThePlate(_ press: PressEffect) throws {
            for appearance in ["night", "day"] {
                var settings = Settings()
                settings.capitalizes = false
                settings.wear(appearance)
                (settings.style.light.press, settings.style.light.strength) = (press, 1)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: 452, height: 280)
                view.layoutIfNeeded()
                let bar = view.barHeight
                #expect(bar > 30)
                view.frame.size.height = bar + view.board.metrics.keysHeight
                let above = CGRect(x: 0, y: 0, width: 452, height: bar)
                let dark = Self.luminances(try #require(view.picture(scale: 2)?.cgImage), above, scale: 2)
                for age in [0.05, 0.1, 0.15] {
                    let lit = Self.luminances(try #require(view.picture(pressed: ["t"], age: age, scale: 2)?.cgImage), above, scale: 2)
                    #expect(zip(lit, dark).allSatisfy { abs($0 - $1) < 0.002 }, "\(press) \(appearance) at \(age)")
                }
            }
        }

        /// A key gets smaller while it is held, and what is under its edge shows: shadow, not a light line.
        @Test(arguments: Settings.Material.allCases) func aHeldSpaceBarHasNoRim(_ material: Settings.Material) throws {
            var settings = Settings()
            settings.wear("day")
            settings.accents()
            (settings.style.material, settings.style.light.press) = (material, .off)
            let view = KeyboardView(document: Nowhere(), settings: settings)
            view.allowsBar = false
            view.frame = CGRect(x: 0, y: 0, width: 452, height: 224)
            view.layoutIfNeeded()
            view.fitItsKeys()
            let row = view.board.grid.rows.count - 1
            let space = view.board.grid.rows[row].firstIndex { $0.key.action == .space }!
            view.show(.pressed(row: row, key: space))
            let picture = try #require(view.picture(scale: 4)?.cgImage)
            let frame = view.board.grid.rows[row][space].frame
            func middle(_ x: Double) -> Double {
                let dots = Self.luminances(picture, CGRect(x: x, y: frame.midY - 6, width: 0.25, height: 12), scale: 4)
                return dots[dots.count / 2]
            }
            let (rim, beside) = (middle(frame.x + 0.25), middle(frame.x - 0.5))
            #expect(rim <= beside + 0.02, "\(material): \(rim) beside \(beside)")
        }

        /// How bright each dot in this part of the picture is, sorted.
        private static func luminances(_ picture: CGImage, _ part: CGRect, scale: Double) -> [Double] {
            let part = CGRect(x: part.minX * scale, y: part.minY * scale, width: part.width * scale, height: part.height * scale).integral
            guard let cut = picture.cropping(to: part) else { return [] }
            var bytes = [UInt8](repeating: 0, count: cut.width * cut.height * 4)
            bytes.withUnsafeMutableBytes {
                CGContext(
                    data: $0.baseAddress, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: cut.width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
            }
            return stride(from: 0, to: bytes.count, by: 4).map {
                Tint(Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255).luminance
            }.sorted()
        }

        private final class Nowhere: TextDocument {
            var textBeforeInput: String? { "" }
            var textAfterInput: String? { "" }
            func insert(_ text: String) {}
            func deleteBackward(_ count: Int) {}
            func moveCursor(by offset: Int) {}
        }
    }
}

extension KeyboardView {
    /// As high as its keys are, which nobody asks for in a test.
    fileprivate func fitItsKeys() {
        frame.size.height = wholeHeight
        layoutIfNeeded()
    }
}

extension Settings {
    /// This look, by day and by night. "night" is the black half of Day & Night whatever the phone is, and "day" the white one.
    mutating func wear(_ id: String) {
        (look, lightLook) = (id == "day" ? "night" : id, nil)
        if look == "night" { style.mode = id == "day" ? .light : .dark }
    }

    /// The look that is worn, to change it.
    var style: Style {
        get { style(dark: true) }
        set { keep(newValue) }
    }

    /// Space, return and 123 in colors of their own.
    mutating func accents() {
        style.keys = [
            "space": KeyColors(cap: Tint(0xF3BB5C), legend: Tint(0x3A2A08)), "return": KeyColors(cap: Tint(0xE85C4A), legend: .white),
            "layer": KeyColors(cap: Tint(0x17907A), legend: .white),
        ]
    }
}
