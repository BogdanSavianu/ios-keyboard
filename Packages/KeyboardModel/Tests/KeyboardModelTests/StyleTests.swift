import Foundation
import KeyboardCore
import Testing

@testable import KeyboardModel

@Suite struct StyleTests {
    private static let forms: [(String, Metrics, width: Double)] = [
        ("folded", Metrics(.folded, split: false), 452), ("turned", Metrics(.foldedTurned, split: false), 528),
        ("open", Metrics(.open, split: false), 669), ("open and turned", Metrics(.openTurned, split: false), 801),
    ]

    private func read(_ json: String) throws -> Settings { try JSONDecoder().decode(Settings.self, from: Data(json.utf8)) }

    @Test func namesAreOnlyOnce() {
        #expect(Set(Style.made.map(\.id)).count == Style.made.count)
        #expect(Set(Style.made.map(\.name)).count == Style.made.count)
    }

    @Test func circusShowsAnotherLookEachTime() throws {
        var settings = Settings()
        #expect(settings.surprise(after: nil) == nil)
        settings.isCircus = true
        var own = Style.night
        (own.id, own.name) = ("own", "Mine")
        settings.keep(own)
        var (last, seen): (String?, Set<String>) = (nil, [])
        for _ in 0..<600 {
            let next = try #require(settings.surprise(after: last))
            #expect(next != last && settings.style(next) != nil)
            seen.insert(next)
            last = next
        }
        #expect(seen == Set(settings.gallery.map(\.id)))
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).isCircus)
    }

    /// The letters must be readable at the brightest moment of any light, 4.5 to 1. White on a color, as real keys have it, and large
    /// signs need 3 to 1.
    @Test(arguments: Style.made) func everyKeyStaysReadableInEveryLight(_ style: Style) {
        for material in style.housing == nil ? Settings.Material.allCases : [style.material] {
            var style = style
            style.material = material
            let theme = Theme(style)
            let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
            var seen: [String: KeyColors] = [:]
            for (y, row) in rows.enumerated() {
                for (x, letter) in row.enumerated() {
                    seen[String(letter)] = theme.colors(
                        of: Key(.character(String(letter))), on: .letters,
                        x: (Double(x) + [0.5, 1, 2][y]) / 10, y: Double(y) / 3)
                }
            }
            for (name, action) in [("shift", KeyAction.shift), ("delete", .delete), ("return", .return), ("emoji", .emoji), ("layer", .layer(.numbers))] {
                for x in [0.05, 0.5, 0.95] { seen["\(name) at \(x)"] = theme.colors(of: Key(action), on: .letters, x: x, y: 0.9) }
            }
            for (name, colors) in seen {
                let usual = colors.cap.contrast(with: colors.legend)
                let isPlain = name.count == 1 && usual >= 5
                #expect(usual >= 3, "\(style.name) \(name) without light: \(usual)")
                var worst = (100.0, "")
                let isColored = theme.isColored(Key(.character("?")), on: .letters, colors) || theme.keys.values.contains(colors)
                for (isRing, palette) in [false, true].flatMap({ ring in Palette.allCases.map { (ring, $0) } }) {
                    var light = LightSettings()
                    // The hardest color anybody could choose is none.
                    (light.press, light.palette, light.color) = (isRing ? .ring : .ripple, palette, .black)
                    let shine = Look.shine(material, colors, on: theme, isColored: isColored, light: light)
                    for stop in palette.stops(custom: light.color) + [.white] {
                        for amount in [0, 0.25, 0.5, 0.75, 1] {
                            let lit = Look.seen(
                                colors, on: theme.plate, opacity: Look.opacity(material), shine: shine, light: stop, amount: amount, isDark: theme.isDark)
                            let contrast = lit.cap.contrast(with: lit.legend)
                            if contrast < worst.0 { worst = (contrast, "\(palette) \(amount)\(isRing ? " ring" : "")") }
                        }
                    }
                }
                // Night and Day have no colors of their own that would cost some of it.
                let (plain, colored) = style.housing == nil ? (4.5, 3.0) : (4.25, 2.5)
                #expect(worst.0 >= (isPlain ? plain : colored), "\(style.name) \(name) \(material): \(worst)")
            }
        }
    }

    @Test(arguments: Style.made) func wordsAboveTheKeysAreReadable(_ style: Style) {
        for isDark in [false, true] {
            let theme = Theme(style, panelIsDark: isDark)
            #expect(theme.reading.letters.legend.contrast(with: theme.board) >= 4.5, "\(style.name)")
            #expect(theme.reading.letters.legend.contrast(with: theme.reading.letters.cap) >= 4.5, "\(style.name)")
        }
    }

    /// Whatever its shape, a key is drawn where it is touched, and never over the one beside it.
    @Test(arguments: KeyForm.allCases) func keysAreDrawnWhereTheyAre(_ form: KeyForm) {
        for (name, metrics, width) in Self.forms {
            let pitch = (width - 2 * metrics.sideInset + metrics.keyGap) / 10
            func frame(_ x: Int, _ y: Int, wide: Double = 1) -> Rect {
                Rect(x: metrics.sideInset + Double(x) * pitch, y: metrics.topInset + Double(y) * (metrics.keyHeight + metrics.rowGap),
                    width: pitch * wide - metrics.keyGap, height: metrics.keyHeight)
            }
            let narrowest = pitch - metrics.keyGap
            func drawn(_ frame: Rect) -> Rect { form.drawn(frame, metrics, narrowest: narrowest) }
            let (key, right, below, wide) = (drawn(frame(0, 0)), drawn(frame(1, 0)), drawn(frame(0, 1)), drawn(frame(2, 3, wide: 5)))
            #expect(abs(key.midX - frame(0, 0).midX) < 0.001 && abs(key.midY - frame(0, 0).midY) < 0.001)
            #expect(right.x - key.x - key.width >= 1.5, "\(name) \(form)")
            #expect(below.y - key.y - key.height >= 1.5, "\(name) \(form)")
            #expect(key.x >= 1 && key.y >= 1, "\(name) \(form)")
            #expect(wide.width > key.width * 3)
            let (shape, usual) = (form.shape(.solid, metrics), key.height)
            #expect(key.width - 2 * shape.side >= 20, "\(name) \(form): room for the letter")
            #expect(key.height - shape.top - shape.bottom >= 20, "\(name) \(form): room for the letter")
            #expect(form.radius(key.height, usual: usual, metrics) <= key.height / 2 + 0.001)
        }
    }

    // MARK: Putting parts back

    @Test func aLookIsPutBackPartByPart() {
        for original in Style.made {
            var changed = original.copy(named: "Mine")
            #expect(changed.isOwn && changed.original == original && Style.Part.allCases.allSatisfy(changed.isOriginal))
            changed.housing = Housing(.black, .metal)
            changed.plate = .white
            (changed.form, changed.lettering, changed.alwaysCapitals) = (.low, .typewriter, !original.alwaysCapitals)
            changed.spacing = Spacing(margin: 0.2, gaps: 0.1)
            (changed.letters.cap, changed.paint) = (.white, Paint([.white, .black]))
            changed.color("layer", KeyColors(cap: .white, legend: .black))
            #expect(changed.keys["symbols"] == changed.keys["layer"])
            changed.put(.firefly, on: "return")
            changed.light.speed = 0.9
            for (number, part) in Style.Part.allCases.enumerated() {
                #expect(!changed.isOriginal(part), "\(original.name) \(part)")
                changed.reset(part)
                #expect(changed.isOriginal(part))
                #expect(Style.Part.allCases.filter(changed.isOriginal).count == number + 1, "the other parts stay")
            }
            (changed.id, changed.name, changed.origin) = (original.id, original.name, nil)
            #expect(changed == original)
        }
    }

    @Test func aCopyIsKeptAndFallsBackToWhatItWasCopiedFrom() throws {
        var settings = Settings()
        let copy = Style.gelato.copy(named: "Sorbet").copy(named: "Sorbet 2")
        #expect(copy.original == .gelato)
        settings.keep(copy)
        settings.look = copy.id
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
        #expect(settings.gallery.last == copy && settings.gallery.count == Style.made.count + 1)
        // Written by a version that didn't know most of it.
        let bare = try read(#"{"look":"own-1","styles":[{"id":"own-1","name":"Old","origin":"gelato"}]}"#)
        #expect(bare.style(dark: true).form == Style.gelato.form && bare.style(dark: true).letters == Style.gelato.letters)
    }

    /// Once there was one spacing for all looks. Each keeps it, until it is changed or put back.
    @Test func theOldSpacingGoesToEveryLook() throws {
        let old = try read(#"{"look":"taffy","spacing":{"margin":0,"gaps":0.25},"styles":[{"id":"own-1","name":"Old","origin":"gelato"}]}"#)
        #expect(old.gallery.count == Style.made.count + 1)
        #expect(old.gallery.allSatisfy { $0.spacing == Spacing(margin: 0, gaps: 0.25) })
        let saved = try JSONEncoder().encode(old)
        #expect(try JSONDecoder().decode(Settings.self, from: saved) == old)
        #expect(try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])["spacing"] == nil)
        var changed = old
        var taffy = changed.style(dark: true)
        taffy.reset(.keys)
        changed.keep(taffy)
        #expect(changed.style(dark: true) == .taffy)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(changed)) == changed, "it doesn't come back")
        #expect(try read(#"{"look":"taffy","spacing":{"margin":1,"gaps":0.75}}"#).styles.isEmpty)
    }

    /// Of a changed look only the change is kept: what we change about it later reaches those who changed something else.
    @Test func aChangedLookFollowsTheOriginalInTheRest() throws {
        func parts(_ style: Style) throws -> Set<String> {
            Set(try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(style)) as? [String: Any]).keys)
        }
        func again(_ style: Style) throws -> Style { try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style)) }
        for made in Style.made {
            var changed = made
            changed.spacing.margin = 0.3
            #expect(try parts(changed) == ["id", "isDifference", "spacing"] && again(changed) == changed)
            // Taken away is a change too.
            (changed.housing, changed.plate, changed.paint, changed.keys) = (nil, nil, nil, [:])
            #expect(try again(changed) == changed)
            // One's own stays as it is, whatever becomes of ours.
            let own = made.copy(named: "Mine")
            #expect(try parts(own).count > 15 && again(own) == own)
        }
        // Saved whole, before that: nothing written means there is none.
        let whole = try JSONDecoder().decode(Style.self, from: Data(#"{"id":"taffy","name":"Taffy","form":"round"}"#.utf8))
        #expect(whole.housing == nil && whole.paint == nil && whole.letters == Style.taffy.letters)
    }

    /// Four looks had capitals only. A copy made then shows both sizes now, as they do.
    @Test func noLookBeginsWithCapitalsOnly() throws {
        #expect(Style.made.allSatisfy { !$0.alwaysCapitals })
        let old = try read(#"{"look":"own-1","styles":[{"id":"own-1","name":"Old","origin":"taffy","isCapital":true}]}"#)
        #expect(old.style(dark: true).name == "Old" && !old.style(dark: true).alwaysCapitals)
        var settings = Settings()
        settings.look = "taffy"
        var changed = settings.style(dark: true).copy(named: "Loud")
        changed.alwaysCapitals = true
        settings.keep(changed)
        settings.look = changed.id
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).style(dark: true).alwaysCapitals)
    }

    /// Another look is worn day and night. Only Night has another half.
    @Test func aLookIsWornInLightModeToo() {
        var settings = Settings()
        #expect(settings.lookInLight == "day")
        settings.look = "taffy"
        #expect(settings.style(dark: false).id == "taffy" && settings.style(dark: true).id == "taffy")
        settings.look = "night"
        #expect(settings.style(dark: false).id == "day" && settings.style(dark: true).id == "night")
    }

    /// Looking through the others changes nothing that was chosen.
    @Test(arguments: [("night", "night"), ("taffy", "day"), ("night", "gelato"), ("taffy", "taffy")])
    func whatWasChosenForLightModeStays(_ look: String, _ light: String) throws {
        var settings = Settings()
        settings.look = look
        settings.lookInLight = light
        #expect(settings.style(dark: false).id == light)
        for other in Style.made { settings.look = other.id }
        settings.look = look
        #expect(settings.style(dark: false).id == light)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).style(dark: false).id == light)
    }

    /// Deleting one's own look goes back to Night and Day, not to a dark keyboard in light mode.
    @Test func withoutAnOwnLookNightAndDayAreBack() {
        var settings = Settings()
        let mine = Style.night.copy(named: "Mine")
        settings.keep(mine)
        settings.look = mine.id
        #expect(settings.style(dark: false) == mine)
        settings.remove(mine.id)
        #expect(settings.style(dark: true) == .night && settings.style(dark: false) == .day)
        settings.keep(mine)
        settings.lookInLight = mine.id
        #expect(settings.style(dark: false) == mine)
        settings.remove(mine.id)
        #expect(settings.style(dark: false) == .day)
    }

    @Test func eachNewLookHasANameOfItsOwn() {
        var settings = Settings()
        for name in ["My Taffy", "My Taffy 2", "My Taffy 3"] {
            let made = settings.newName(for: .taffy)
            #expect(made == name)
            settings.keep(Style.taffy.copy(named: made))
        }
        // A copy of a copy.
        #expect(settings.newName(for: settings.styles[1]) == "My Taffy 4")
        #expect(settings.newName(for: .night) == "My Night")
    }

    /// The keys across the keyboard have many colors, their print only one, once it was chosen.
    @Test func aPrintOnPaintedKeysStaysAsChosen() throws {
        var style = Style.gelato
        let yellow = Tint(0xF8DF7C)
        #expect(style.colors(ofLetters: true, x: 0.1, y: 0.1).legend != yellow)
        style.paint?.print = yellow
        for x in [0.05, 0.5, 0.95] { #expect(style.colors(ofLetters: true, x: x, y: 0.2).legend == yellow) }
        #expect(style.colors(ofLetters: false, x: 0.1, y: 0.9).legend != yellow)
        #expect(try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style)) == style)
    }

    @Test func eachSectionIsPutBackAlone() {
        var changed = Settings()
        (changed.suggests, changed.tools, changed.hotkeys) = (false, [.paste], ["a": .tool(.paste)])
        (changed.clipboard.isOn, changed.clipboard.clears, changed.clipboard.skipsSecrets) = (true, 7, !changed.clipboard.skipsSecrets)
        (changed.corrects, changed.spaceText, changed.feelStrength) = (false, "hi", 0.1)
        (changed.shortcuts, changed.usesSystemShortcuts) = ([Shortcut(typed: "@@", text: "name@example.com")], false)
        changed.keepsLog = true
        for (number, part) in Settings.Part.allCases.enumerated() {
            #expect(!changed.isUsual(part), "\(part)")
            changed.reset(part)
            #expect(Settings.Part.allCases.filter(changed.isUsual).count == number + 1, "the other sections stay")
        }
        #expect(changed.keepsLog && changed.clipboard.isOn && changed.clipboard.clears == 7, "switched off, it would delete what was kept")
        (changed.keepsLog, changed.clipboard.isOn, changed.clipboard.clears) = (false, false, 0)
        #expect(changed == Settings())
    }

    // MARK: In the settings

    /// One a newer version has made is a usual key here, and the others stay.
    @Test func artisanKeysAreKept() throws {
        var settings = Settings()
        var style = Style.taffy
        (style.artisans, style.labelsArtisans) = (["q": .fireCoral, "delete": .firefly], false)
        settings.keep(style)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: data) == settings)
        let newer = try #require(String(data: data, encoding: .utf8)).replacing("coral-fire", with: "comet")
        let read = try #require(try read(newer).style("taffy"))
        #expect(read.artisans == ["delete": .firefly] && read.name == style.name)
        // The firefly took the axolotl's place.
        let older = try #require(String(data: data, encoding: .utf8)).replacing("firefly", with: "axolotl")
        #expect(try #require(try self.read(older).style("taffy")).artisans == style.artisans)
        // And the dragon the lion's.
        let lion = try #require(String(data: data, encoding: .utf8)).replacing("firefly", with: "guardian")
        #expect(try #require(try self.read(lion).style("taffy")).artisans["delete"] == .dragon)
    }

    /// The Typewriter's round keys take none. With another shape, those chosen before are there again.
    @Test func roundKeysTakeNoArtisans() {
        var style = Style.typewriter
        style.put(.dusk, on: "q")
        #expect(!style.takesArtisans && style.artisan(on: "q") == nil && !style.parts.contains(.artisans))
        style.form = .round
        #expect(style.artisan(on: "q") == .dusk && style.parts == Style.Part.allCases)
        #expect(Style.made.filter { !$0.takesArtisans }.map(\.id) == ["typewriter"])
    }

    /// From the narrowest key there is to the space bar of the open phone, turned.
    @Test func anArtisanIsStretchedLittle() {
        for artisan in Artisan.allCases {
            #expect(artisan.widths == artisan.widths.sorted())
            for ratio in stride(from: 0.57, through: 24, by: 0.01) {
                let width = artisan.picture(for: ratio)
                if ratio > 11.7 {
                    // Part of the longest comes twice.
                    #expect(width == 11, "\(artisan) \(ratio)")
                } else if artisan.isPulled(width) {
                    // What its body is pulled by, without the head and the end.
                    #expect((0.75...1.3).contains((ratio - 1.2) / (width - 1.2)), "\(artisan) \(ratio)")
                } else if artisan == .dragon || width < ratio * Artisan.little {
                    #expect(abs(log(ratio / width)) <= log(Artisan.little), "\(artisan) \(ratio)")
                } else {
                    // It is cut: what stays has to be enough for both ends.
                    #expect(width > ratio && ratio > artisan.head + 0.4, "\(artisan) \(ratio)")
                }
            }
        }
        #expect(!Artisan.refused.contains("space"))
    }

    /// Whoever had chosen something before there were looks still has it.
    @Test func oldChoicesStay() throws {
        let old = #"{"light":{"press":"ring","palette":"cool","strength":0.7},"material":"clear","appearance":"dark","accentKeys":true}"#
        let settings = try read(old)
        #expect(settings.look == "night" && settings.lookInLight == "night")
        let style = settings.style(dark: false)
        #expect(style.light.press == .ring && style.light.palette == .cool && style.light.strength == 0.7)
        #expect(style.material == .clear)
        #expect(style.keys["return"] != nil && style.keys["layer"] != nil)
        // The other one has them too, for when it is chosen.
        #expect(settings.style("day")?.light.press == .ring)
        #expect(settings.gallery.count == Style.made.count)
        #expect(settings.style("taffy") == Style.made.first { $0.id == "taffy" })
        // And once saved the new way, nothing changes.
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(again == settings)
    }

    @Test(arguments: [("automatic", "night", "day"), ("light", "day", "day"), ("dark", "night", "night")])
    func darkAndLightStayAsTheyWere(_ appearance: String, _ dark: String, _ light: String) throws {
        let settings = try read("{\"appearance\":\"\(appearance)\"}")
        #expect(settings.style(dark: true).id == dark)
        #expect(settings.style(dark: false).id == light)
        #expect(settings.styles.isEmpty)
    }

    @Test func aLookOfOnesOwnIsKept() throws {
        var settings = Settings()
        var mine = try #require(settings.style("taffy"))
        (mine.id, mine.name) = ("mine", "Acadele")
        mine.keys["a"] = KeyColors(cap: .black, legend: .white)
        settings.keep(mine)
        settings.look = "mine"
        var again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(again.style(dark: true) == mine && again.style(dark: false) == mine)
        #expect(again.gallery.count == Style.made.count + 1)
        again.remove("mine")
        #expect(again.style(dark: true) == .night)
    }

    /// Changing one of ours keeps the change beside the original, which can come back.
    @Test func ourLooksCanBeChangedAndComeBack() throws {
        var settings = Settings()
        let original = try #require(settings.style("gelato"))
        var changed = original
        changed.housing = nil
        changed.form = .low
        settings.keep(changed)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).style("gelato") == changed)
        #expect(settings.gallery.count == Style.made.count)
        settings.remove("gelato")
        #expect(settings.style("gelato") == original && settings.styles.isEmpty)
        settings.keep(changed)
        settings.keep(original)
        #expect(settings.styles.isEmpty)
    }

    /// One part that a newer version wrote doesn't cost the rest of the look, and one broken look not the others.
    @Test func looksFromAnotherVersionKeepWhatTheyCan() throws {
        let saved = #"{"look":"mine","styles":[{"name":"no id"},{"id":"mine","name":"Mine","form":"hexagon","letters":{"cap":{"red":1,"green":0,"blue":0},"legend":{"red":1,"green":1,"blue":1}},"housing":{"color":{"red":0,"green":0,"blue":1},"finish":"marble"}}]}"#
        let settings = try read(saved)
        let style = settings.style(dark: true)
        #expect(settings.styles.count == 1 && settings.lightLook == nil)
        #expect(style.name == "Mine" && style.form == .flat && style.letters.cap == Tint(1, 0, 0))
        #expect(style.housing == Housing(Tint(0, 0, 1)))
        #expect(style.sides == Style.night.sides)
        // A look that is gone.
        #expect(try read(#"{"look":"gone","lightLook":"gone too"}"#).style(dark: false) == .day)
    }

    @Test func paintRunsAcross() {
        let steps = Paint([.black, .white], isSmooth: false)
        #expect(steps.color(atX: 0.2, 0) == .black && steps.color(atX: 0.8, 1) == .white)
        let smooth = Paint([.black, .white])
        #expect(abs(smooth.color(atX: 0.5, 0).red - 0.5) < 0.001)
        // Slanted, it is further along at the bottom, or, the other way, at the top.
        #expect(Paint([.black, .white], slant: 0.3).color(atX: 0.5, 1).red > Paint([.black, .white], slant: 0.3).color(atX: 0.5, 0).red)
        #expect(Paint([.black, .white], slant: -0.3).color(atX: 0.5, 1).red < Paint([.black, .white], slant: -0.3).color(atX: 0.5, 0).red)
        for x in [-0.5, 0, 0.5, 1, 1.5] { for y in [-0.4, 0, 1.2] { _ = Paint([.black, .white], slant: -0.3).color(atX: x, y) } }
        #expect(Paint([]).color(atX: 0.5, 0.5) == .white)
    }
}
