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
        let materials = style.housing == nil ? Settings.Material.allCases : [style.material]
        for (material, inDark) in materials.flatMap({ [($0, false), ($0, true)] }) {
            var style = style.seen(inDark: inDark)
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
            let theme = Theme(style.seen(inDark: isDark), panelIsDark: isDark)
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

    /// Once there was one spacing for all looks. Each keeps it, until it is changed or put back, but not the margin in a case: the keys would
    /// stand at its very edge.
    @Test func theOldSpacingGoesToEveryLook() throws {
        let old = try read(#"{"look":"night","spacing":{"margin":0,"gaps":0.25},"styles":[{"id":"own-1","name":"Old","origin":"day"}]}"#)
        #expect(old.gallery.count == Style.made.count + 1 && old.gallery.contains { $0.id == "own-1" && $0.housing == nil })
        #expect(old.gallery.allSatisfy { $0.spacing == Spacing(margin: $0.housing == nil ? 0 : 1, gaps: 0.25) })
        let saved = try JSONEncoder().encode(old)
        #expect(try JSONDecoder().decode(Settings.self, from: saved) == old)
        #expect(try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])["spacing"] == nil)
        var changed = old
        var night = changed.style(dark: true)
        night.reset(.keys)
        changed.keep(night)
        #expect(changed.style(dark: true) == .night)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(changed)) == changed, "it doesn't come back")
        #expect(try read(#"{"look":"taffy","spacing":{"margin":1,"gaps":0.75}}"#).styles.isEmpty)
    }

    /// However little margin was chosen, a case is seen around the keys. The usual margin, and more, are what they are without one.
    @Test func aCaseAlwaysHasAnEdge() {
        for style in Style.made {
            var style = style
            #expect(style.room == style.spacing)
            var last = -1.0
            for margin in stride(from: 0.0, through: 2, by: 0.125) {
                style.spacing.margin = margin
                #expect(style.room.margin > last && style.room.gaps == style.spacing.gaps, "the slider moves something everywhere")
                last = style.room.margin
                #expect(style.housing == nil || margin >= 1 ? last == margin : last >= 0.8, "\(style.name) \(margin)")
            }
        }
    }

    /// A white case would shine in the dark.
    @Test func gelatoIsDarkInTheDark() throws {
        let (day, night) = (Style.gelato.seen(inDark: false), Style.gelato.seen(inDark: true))
        #expect(!day.isDark && day.housing?.color == Style.gelato.housing?.color && day.plate == Style.gelato.plate)
        #expect(try night.isDark && #require(night.housing).color.luminance < 0.05)
        #expect(night.seen(inDark: false) == night, "what was seen, and then changed, is the same by day")
        #expect(day.letters == night.letters && day.paint == night.paint)
        #expect(Style.made.filter(\.hasModes).map(\.id) == ["night", "gelato"])
        for style in Style.made where !style.hasModes { #expect(style.seen(inDark: true) == style && style.seen(inDark: false) == style) }
        // It is kept with one's own copy. A case saved before that has one color.
        let own = Style.gelato.copy(named: "Mine")
        #expect(try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(own)) == own)
        #expect(try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(Style.gelato)) == .gelato)
        let older = try JSONDecoder().decode(Housing.self, from: Data(#"{"color":{"red":1,"green":1,"blue":1},"finish":"matte"}"#.utf8))
        #expect(older == Housing(.white))
        // Between the keys pink was chosen before there was a dark case: it is pink in the dark too.
        let pink = try JSONDecoder().decode(
            Style.self, from: Data(#"{"id":"gelato","isDifference":true,"plate":{"red":1,"green":0.5,"blue":0.75}}"#.utf8))
        #expect(pink.seen(inDark: true).plate == Tint(1, 0.5, 0.75) && pink.housing?.color == Style.gelato.housing?.color)
    }

    /// In the app: a color that is chosen is the same by day and by night, and what is around it goes on changing. A case taken away and put back is
    /// the one before.
    @Test(arguments: [false, true]) func theCaseIsChangedAsItIsSeen(_ inDark: Bool) {
        for made in Style.made {
            let seen = made.seen(inDark: inDark)
            var style = made
            style[caseInDark: inDark] = Tint(0.2, 0.6, 0.4)
            for dark in [false, true] {
                let (now, before) = (style.seen(inDark: dark), made.seen(inDark: dark))
                #expect(now.housing?.color == (made.housing == nil ? nil : Tint(0.2, 0.6, 0.4)) && now.plate == before.plate, "\(made.name)")
            }
            style = made
            style[plateInDark: inDark] = Tint(0.9, 0.5, 0.1)
            for dark in [false, true] {
                let (now, before) = (style.seen(inDark: dark), made.seen(inDark: dark))
                #expect(now.plate == Tint(0.9, 0.5, 0.1) && now.housing?.color == before.housing?.color && !now.isDark && now.letters == before.letters)
            }
            // Both chosen: there is only one case.
            style[caseInDark: inDark] = Tint(0.2, 0.6, 0.4)
            #expect(style.housing?.inDark == nil)
            // None, and back.
            style = made
            style.setCase(nil, inDark: inDark)
            #expect(style.housing == nil && style.plate == seen.plate)
            style.setCase(made.housing?.finish ?? .metal, inDark: inDark)
            if made.housing != nil { #expect(style == made, "\(made.name)") } else { #expect(style.housing?.finish == .metal && style.plate != nil) }
            let cased = style.housing?.inDark
            style.setCase(.wood, inDark: inDark)
            #expect(style.housing?.finish == .wood && style.housing?.inDark == cased)
        }
    }

    /// Black by night, white by day, and all that is changed is on both.
    @Test func dayAndNightAreOneLook() throws {
        func again(_ style: Style) throws -> Style { try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style)) }
        let made = Style.night
        let (dark, light) = (made.seen(inDark: true), made.seen(inDark: false))
        #expect(dark.isDark && !light.isDark && light.letters.cap == .white && dark.letters.cap.luminance < 0.05)
        #expect(!dark.hasModes && !light.hasModes && dark.seen(inDark: false) == dark)
        #expect((light.letters, light.sides, light.material) == (Style.day.letters, Style.day.sides, Style.day.material))
        // Always dark, or always light.
        var style = made
        for (mode, isDark) in [(Style.Mode.light, false), (.dark, true)] {
            style.mode = mode
            #expect(style.seen(inDark: true) == style.seen(inDark: false) && style.seen(inDark: !isDark).isDark == isDark)
            #expect(try again(style) == style && !style.isOriginal(.colors))
        }
        style.reset(.colors)
        #expect(style == made)
        // One key, and all letters.
        style.color("return", KeyColors(cap: Tint(0xE85C4A), legend: .white))
        style[capOfLetters: true, inDark: true] = Tint(0x2E6B4F)
        for inDark in [true, false] {
            let seen = style.seen(inDark: inDark)
            #expect(seen.keys["return"]?.cap == Tint(0xE85C4A) && seen.letters.cap == Tint(0x2E6B4F))
            #expect(seen.sides == made.seen(inDark: inDark).sides && seen.isDark == inDark)
        }
        // A print of another color leaves the keys as they are.
        style[printOfLetters: false, inDark: false] = Tint(0xD0453A)
        #expect(style.seen(inDark: true).sides == KeyColors(cap: dark.sides.cap, legend: Tint(0xD0453A)))
        #expect(style.seen(inDark: false).sides == KeyColors(cap: light.sides.cap, legend: Tint(0xD0453A)))
        #expect(try again(style) == style)
    }

    /// It gets a board, holes and a knob one by one.
    @Test(arguments: [true, false]) func dayAndNightGetABoardWithHoles(_ inDark: Bool) throws {
        func again(_ style: Style) throws -> Style { try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style)) }
        let made = Style.night
        #expect(!made.hasKnob && made.housing == nil && !made[holesInDark: inDark])
        var style = made
        style[holesInDark: inDark] = true
        for dark in [true, false] {
            let seen = style.seen(inDark: dark)
            let (housing, plate) = (try #require(seen.housing), try #require(seen.plate))
            #expect(housing.finish == .metal && housing.showsHoles && seen.isDark == dark)
            // White keys have a white plate, whiter than the silver around it. At night it is the darkest.
            #expect(dark ? plate.luminance < housing.color.luminance : plate.luminance > housing.color.luminance + 0.15)
        }
        style.hasKnob = true
        #expect(try again(style) == style)
        // Light goes through them until somebody says no. That stays with another finish, and holes saved before one could choose have light.
        #expect(style.housing?.lightsHoles == true)
        let saved = try #require(String(data: JSONEncoder().encode(style), encoding: .utf8))
        #expect(saved.contains(#""lightsHoles":true"#))
        let before = saved.replacing(#""lightsHoles":true,"#, with: "").replacing(#","lightsHoles":true"#, with: "")
        #expect(try !before.contains("lightsHoles") && JSONDecoder().decode(Style.self, from: Data(before.utf8)) == style)
        style.housing?.lightsHoles = false
        style.setCase(.matte, inDark: inDark)
        #expect(style.housing?.showsHoles == true && style.housing?.lightsHoles == false)
        #expect(try again(style) == style)
        // Without holes the board stays. Wood has none, and the choice is not forgotten.
        style[holesInDark: inDark] = false
        #expect(style.housing != nil && style.hasKnob)
        style[holesInDark: inDark] = true
        style.setCase(.wood, inDark: inDark)
        #expect(!style[holesInDark: inDark] && style.housing?.hasHoles == true)
        style.setCase(nil, inDark: inDark)
        style.hasKnob = false
        #expect(style == made, "without all of it it is what it was")
        style.hasKnob = true
        #expect(style.isOriginal(.colors) && !style.isOriginal(.housing))
        style.reset(.housing)
        #expect(style == made)
    }

    /// A color somebody chose between the keys is theirs, with a case and without.
    @Test(arguments: [true, false]) func aChosenPlateOutlivesItsCase(_ inDark: Bool) {
        var style = Style.night
        style[plateInDark: inDark] = Tint(0x1B2A6B)
        style.setCase(nil, inDark: inDark)
        #expect(style.plate == Tint(0x1B2A6B))
        style[holesInDark: inDark] = true
        for dark in [true, false] { #expect(style.seen(inDark: dark).plate == Tint(0x1B2A6B)) }
        #expect(style.seen(inDark: true).housing?.color != style.seen(inDark: false).housing?.color)
        style.setCase(nil, inDark: inDark)
        #expect(style.plate == Tint(0x1B2A6B))
    }

    // MARK: From when Night and Day were two

    /// Night with a board, holes, a knob and three colored keys, and Day with the same but one key: as it was saved until 2026-12-26.
    @Test func whatWasOnNightAndDayIsOnBoth() throws {
        let key = #"{"cap":{"red":1,"green":0.5,"blue":0.25},"legend":{"red":1,"green":1,"blue":1}}"#
        func board(_ color: String, _ plate: String) -> String {
            #""hasKnob":true,"plate":\#(plate),"housing":{"color":\#(color),"finish":"metal","strip":[],"hasScrews":true,"hasHoles":true,"smiles":false}"#
        }
        func tint(_ hex: UInt32) throws -> String { try #require(String(data: JSONEncoder().encode(Tint(hex)), encoding: .utf8)) }
        let night = try #"{"id":"night","isDifference":true,"keys":{"return":\#(key),"layer":\#(key)},"artisans":{"space":"coral"},"# + board(tint(0x1F1F24), tint(0x09080B)) + "}"
        let day = try #"{"id":"day","isDifference":true,"keys":{"return":\#(key),"q":\#(key)},"# + board(tint(0xD2D5DD), tint(0xF1F2F5)) + "}"
        let settings = try read(#"{"look":"night","styles":[\#(night),\#(day)]}"#)
        #expect(settings.look == "night" && settings.lightLook == nil && settings.styles.map(\.id) == ["night"])
        var wanted = Style.night
        wanted[holesInDark: true] = true
        wanted.housing?.hasScrews = true
        wanted.hasKnob = true
        let orange = KeyColors(cap: Tint(1, 0.5, 0.25), legend: .white)
        for name in ["return", "layer", "q"] { wanted.keys[name] = orange }
        wanted.artisans = ["space": .coral]
        #expect(settings.style("night") == wanted)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings, "only once")
        // Changed on one of them only, it is on both too, with ours for the other mode.
        for one in [night, day] {
            let style = try #require(try read(#"{"look":"night","styles":[\#(one)]}"#).style("night"))
            #expect(style.hasKnob && style.housing == wanted.housing && style.plate == wanted.plate && style.keys["return"] == orange)
        }
        #expect(try read(#"{"look":"night"}"#) == Settings())
    }

    /// A color between the keys that only one of them had, without a case, is on both.
    @Test(arguments: ["night", "day"]) func aPlateWithoutACaseStays(_ id: String) throws {
        let style = try #require(try read(#"{"look":"\#(id)","styles":[{"id":"\#(id)","isDifference":true,"plate":{"red":0.4,"green":0.2,"blue":0.6}}]}"#).style("night"))
        #expect(style.plate == Tint(0.4, 0.2, 0.6) && style.housing == nil)
        #expect([true, false].allSatisfy { style.seen(inDark: $0).plate == style.plate })
    }

    /// Until 2026-12-26 a changed look was saved whole. Night's has a light side now like any other, and is called as it is now.
    @Test func aNightThatWasSavedWholeGetsItsLightSide() throws {
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Style.night.copy(named: "Night"))) as? [String: Any])
        for new in ["isBoth", "lettersInLight", "sidesInLight", "mode", "isDifference", "origin"] { old[new] = nil }
        old["id"] = "night"
        let data = try JSONSerialization.data(withJSONObject: ["look": "night", "styles": [old]])
        let style = try #require(try JSONDecoder().decode(Settings.self, from: data).style("night"))
        #expect(style == .night)
        // One's own copy of it has one side, and each part that is put back leaves keys and plate for the same light.
        (old["id"], old["origin"]) = ("own-1", "night")
        let copy = try JSONDecoder().decode(Style.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(!copy.hasModes && copy.isDark && copy.isOriginal(.housing))
        try Self.putBackPartByPart(copy)
    }

    private static func putBackPartByPart(_ copy: Style) throws {
        for parts in [[Style.Part.housing], [.colors], [.housing, .colors], [.colors, .housing]] {
            var style = copy
            for part in parts { style.reset(part) }
            for inDark in [true, false] {
                let seen = style.seen(inDark: inDark)
                #expect(seen.isDark == (seen.letters.cap.luminance < 0.18), "\(parts), \(inDark)")
            }
            #expect(style.isBoth == parts.contains(.colors))
        }
    }

    /// A print that can't be read on the keys of the other mode is not put there.
    @Test func aPrintCanBeReadInBothModes() {
        for inDark in [true, false] {
            for areLetters in [true, false] {
                for color in [Tint(0x202020), .white, .black, Tint(0xD0453A), Tint(0xFFE9A8), Tint(0x12405F)] {
                    var style = Style.night
                    style[printOfLetters: areLetters, inDark: inDark] = color
                    #expect(style[printOfLetters: areLetters, inDark: inDark] == color)
                    let other = style.seen(inDark: !inDark)
                    let key = areLetters ? other.letters : other.sides
                    #expect(key.legend.contrast(with: key.cap) >= 3)
                    #expect(color.contrast(with: key.cap) < 3 || key.legend == color)
                }
            }
        }
    }

    /// Colors chosen for each mode stay in it. One that only one of them had is for both.
    @Test func theColorsOfNightAndDayStay() throws {
        let (red, blue) = (#"{"red":1,"green":0,"blue":0}"#, #"{"red":0,"green":0,"blue":1}"#)
        func letters(_ cap: String) -> String { #""letters":{"cap":\#(cap),"legend":{"red":1,"green":1,"blue":1}}"# }
        func board(_ color: String) -> String { #""plate":{"red":0,"green":0.5,"blue":0},"housing":{"color":\#(color),"finish":"matte"}"# }
        let both = try #require(try read(#"{"look":"night","styles":[{"id":"night","isDifference":true,\#(letters(red)),\#(board(red))},{"id":"day","isDifference":true,\#(letters(blue)),\#(board(blue))}]}"#).style("night"))
        let (dark, light) = (both.seen(inDark: true), both.seen(inDark: false))
        #expect(dark.letters.cap == Tint(1, 0, 0) && dark.housing?.color == Tint(1, 0, 0))
        #expect(light.letters.cap == Tint(0, 0, 1) && light.housing?.color == Tint(0, 0, 1) && light.sides == Style.day.sides)
        #expect(dark.plate == Tint(0, 0.5, 0) && light.plate == dark.plate)
        let one = try #require(try read(#"{"look":"night","styles":[{"id":"day","isDifference":true,\#(board(blue))}]}"#).style("night"))
        #expect(one.seen(inDark: true).housing?.color == Tint(0, 0, 1) && one.housing?.inDark == nil && one.seen(inDark: true).letters == Style.night.letters)
    }

    /// Whoever wore one of them in both modes still does.
    @Test(arguments: [
        ("night", nil, "night", nil, Style.Mode.automatic), ("night", "same", "night", nil, .dark), ("day", nil, "night", nil, .light),
        ("day", "same", "night", nil, .light), ("taffy", "day", "taffy", "night", .automatic), ("taffy", nil, "taffy", nil, .automatic),
        ("night", "gelato", "night", "gelato", .automatic), ("taffy", "same", "taffy", nil, .automatic),
        ("taffy", "night", "taffy", "night", .dark), ("day", "gelato", "night", "gelato", .light),
        // White in the dark and black in light mode can't be had anymore.
        ("day", "night", "night", nil, .automatic),
    ] as [(String, String?, String, String?, Style.Mode)])
    func whatWasWornIsWorn(_ look: String, _ light: String?, _ now: String, _ nowInLight: String?, _ mode: Style.Mode) throws {
        let settings = try read(#"{"look":"\#(look)"\#(light.map { #","lightLook":"\#($0)""# } ?? "")}"#)
        #expect(settings.look == now && settings.lightLook == nowInLight && settings.style("night")?.mode == mode)
        #expect(mode != .light || !settings.style(dark: true).seen(inDark: true).isDark)
        #expect(mode != .dark || settings.style(dark: false).seen(inDark: false).isDark)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    /// One's own copy of Day is as white as it was, in both modes.
    @Test func aCopyOfDayStaysWhite() throws {
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Style.day)) as? [String: Any])
        for new in ["isBoth", "lettersInLight", "sidesInLight", "mode"] { old[new] = nil }
        (old["id"], old["name"], old["origin"]) = ("own-1", "Mine", "day")
        let data = try JSONSerialization.data(withJSONObject: ["look": "own-1", "styles": [old]])
        let style = try JSONDecoder().decode(Settings.self, from: data).style(dark: true)
        #expect(style.name == "Mine" && style.origin == "night" && !style.hasModes && !style.isDark)
        #expect(style.letters == Style.day.letters && style.sides == Style.day.sides)
        #expect(style.original == .night && style.isOriginal(.housing))
        try Self.putBackPartByPart(style)
    }

    /// Changing one key saved all of them, the space bar that was dark blue among them.
    @Test func taffysOldSpaceBarIsPastelToo() throws {
        func space(_ hex: UInt32) throws -> KeyColors? {
            var old = Style.taffy
            old.color("return", KeyColors(cap: .black, legend: .white))
            old.color("space", KeyColors(cap: Tint(hex), legend: .white))
            let read = try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(old))
            #expect(read.keys["return"]?.cap == .black)
            return read.keys["space"]
        }
        #expect(try space(0x12405F) == Style.taffy.keys["space"])
        #expect(try space(0x00FF00)?.cap == Tint(0x00FF00))
    }

    /// In the shade pastel plastic is a deeper color, not a dirty one. All other colors only get darker.
    @Test func pastelKeysKeepTheirColorInTheShade() throws {
        func strength(_ tint: Tint) -> Double { 1 - min(tint.red, tint.green, tint.blue) / max(tint.red, tint.green, tint.blue) }
        for style in [Style.gelato, .taffy] {
            for color in try #require(style.paint).colors {
                #expect(color.luminance > 0.45, "\(style.name) is pastel")
                #expect(color.inShade.luminance < color.luminance * 0.6 && strength(color.inShade) > strength(color) * 1.8, "\(style.name)")
            }
        }
        for color in [Tint(0xEFECE6), Tint(0x1B1B1C), Tint(0xE5606C), .white, .black] { #expect(color.inShade == color.mixed(with: .black, 0.78)) }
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

    @Test func aLookIsWornInLightModeToo() {
        var settings = Settings()
        #expect(settings.lookInLight == "night")
        settings.look = "taffy"
        #expect(settings.style(dark: false).id == "taffy" && settings.style(dark: true).id == "taffy")
    }

    /// Looking through the others changes nothing that was chosen.
    @Test(arguments: [("night", "night"), ("taffy", "night"), ("night", "gelato"), ("taffy", "taffy")])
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

    @Test func withoutAnOwnLookDayAndNightIsBack() {
        var settings = Settings()
        let mine = Style.night.copy(named: "Mine")
        settings.keep(mine)
        settings.look = mine.id
        #expect(settings.style(dark: false) == mine)
        settings.remove(mine.id)
        #expect(settings.style(dark: true) == .night && settings.style(dark: false) == .night)
        settings.keep(mine)
        settings.lookInLight = mine.id
        #expect(settings.style(dark: false) == mine)
        settings.remove(mine.id)
        #expect(settings.style(dark: false) == .night && settings.lightLook == nil)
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
        #expect(settings.newName(for: .night) == "My Day & Night")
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
        style.artisans = ["q": .fireCoral, "delete": .firefly]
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
                } else if artisan.staysWhole || width < ratio * Artisan.little {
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
        // It was dark in light mode too.
        #expect(style.mode == .dark && style.seen(inDark: false).isDark)
        #expect(settings.gallery.count == Style.made.count)
        #expect(settings.style("taffy") == Style.made.first { $0.id == "taffy" })
        // And once saved the new way, nothing changes.
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(again == settings)
    }

    @Test(arguments: [("automatic", true, false), ("light", false, false), ("dark", true, true)])
    func darkAndLightStayAsTheyWere(_ appearance: String, _ dark: Bool, _ light: Bool) throws {
        let settings = try read("{\"appearance\":\"\(appearance)\"}")
        #expect(settings.look == "night" && settings.lightLook == nil)
        #expect(settings.style(dark: true).seen(inDark: true).isDark == dark)
        #expect(settings.style(dark: false).seen(inDark: false).isDark == light)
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
        #expect(try read(#"{"look":"gone","lightLook":"gone too"}"#).style(dark: false) == .night)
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
