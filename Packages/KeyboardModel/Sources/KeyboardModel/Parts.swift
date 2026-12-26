import Foundation

/// What can be put back alone: each section of the app, and each part of a look.
extension Settings {
    public enum Part: CaseIterable, Sendable {
        case rows, tools, hotkeys, shortcuts, clipboard, text, keys, feel
    }

    public mutating func reset(_ part: Part) {
        let usual = Settings()
        switch part {
        case .rows:
            (suggests, showsTools) = (usual.suggests, usual.showsTools)
            (showsNumberRow, showsNumbersOnLetters) = (usual.showsNumberRow, usual.showsNumbersOnLetters)
        case .tools: tools = usual.tools
        case .hotkeys: hotkeys = usual.hotkeys
        case .shortcuts: (shortcuts, usesSystemShortcuts) = (usual.shortcuts, usual.usesSystemShortcuts)
        case .clipboard:
            // Switched off, it deletes what was kept, and how often it was emptied only ever goes up. Neither is a choice to put back.
            let (isOn, clears) = (clipboard.isOn, clipboard.clears)
            clipboard = usual.clipboard
            (clipboard.isOn, clipboard.clears) = (isOn, clears)
        case .text:
            (corrects, capitalizes) = (usual.corrects, usual.capitalizes)
            (doubleSpacePeriod, smartPunctuation) = (usual.doubleSpacePeriod, usual.smartPunctuation)
        case .keys: (split, compact, spaceText) = (usual.split, usual.compact, usual.spaceText)
        case .feel: (sound, feel, feelStrength) = (usual.sound, usual.feel, usual.feelStrength)
        }
    }

    public func isUsual(_ part: Part) -> Bool {
        var other = self
        other.reset(part)
        return other == self
    }
}

extension Style {
    public enum Part: String, CaseIterable, Sendable {
        case housing, keys, colors, artisans, light

        public var title: String {
            switch self {
            case .housing: "Case"
            case .keys: "Keys"
            case .colors: "Colors"
            case .artisans: "Artisans"
            case .light: "Light"
            }
        }
    }

    /// The look of ours that this one is, or was copied from.
    public var original: Style {
        Style.made.first { $0.id == id } ?? Style.made.first { $0.id == origin } ?? .night
    }

    public var isOwn: Bool { !Style.made.contains { $0.id == id } }

    /// What can be changed about it.
    public var parts: [Part] { Part.allCases.filter { $0 != .artisans || takesArtisans } }

    public mutating func reset(_ part: Part) {
        let original = original
        switch part {
        case .housing:
            (housing, hasKnob, plate) = (original.housing, original.hasKnob, original.plate)
            // A copy from when Night and Day were two looks has only one side.
            isNight = original.isBoth && !isBoth ? letters.cap.luminance < 0.18 : original.isNight
        case .keys:
            (form, material, spacing) = (original.form, original.material, original.spacing)
            (lettering, alwaysCapitals) = (original.lettering, original.alwaysCapitals)
        case .colors:
            (letters, sides, paint, keys) = (original.letters, original.sides, original.paint, original.keys)
            (lettersInLight, sidesInLight, mode, isBoth) = (original.lettersInLight, original.sidesInLight, original.mode, original.isBoth)
        case .artisans: artisans = original.artisans
        case .light: light = original.light
        }
    }

    public func isOriginal(_ part: Part) -> Bool {
        var other = self
        other.reset(part)
        return other == self
    }

    /// One's own look, which begins as this one.
    public func copy(named name: String) -> Style {
        var copy = self
        (copy.id, copy.name, copy.origin) = ("own-" + UUID().uuidString, name, original.id)
        return copy
    }

    // MARK: Changing the case

    /// The board of a look that has none of ours, by day and by night: a white plate has to be whiter than the silver around it.
    static let byDay = Housing.Dark(color: Tint(0xD2D5DD), plate: Tint(0xF1F2F5))
    static let byNight = Housing.Dark(color: Tint(0x1F1F24), plate: Tint(0x09080B))

    /// None takes it away. What lies between the keys stays as it was seen, and our own case comes back as it was.
    /// - Parameter inDark: whether the phone is dark.
    public mutating func setCase(_ finish: Housing.Finish?, inDark: Bool) {
        guard let finish else {
            plate = seen(inDark: inDark).plate
            housing = nil
            // Ours only lay in a case that is gone.
            if original.housing == nil, plate == Self.byDay.plate || plate == Self.byNight.plate { plate = original.plate }
            return
        }
        if housing != nil { return housing!.finish = finish }
        if let made = original.housing, plate == original.seen(inDark: isSeenDark(inDark)).plate {
            (housing, plate, isNight) = (made, original.plate, original.isNight)
            housing!.finish = finish
        } else if isBoth {
            housing = Housing(Self.byDay.color, finish)
            housing!.inDark = Housing.Dark(color: Self.byNight.color, plate: plate ?? Self.byNight.plate)
            plate = plate ?? Self.byDay.plate
        } else {
            let color = self[caseInDark: inDark]
            if plate == nil { plate = isDark ? Self.byNight.plate : Self.byDay.plate }
            housing = Housing(color, finish)
        }
    }

    /// Small holes in the case. A look without one gets it with them.
    public subscript(holesInDark inDark: Bool) -> Bool {
        get { housing?.showsHoles ?? false }
        set {
            if newValue, housing == nil { setCase(.metal, inDark: inDark) }
            housing?.hasHoles = newValue
        }
    }

    /// The case's color, or the one it would have. One that was chosen is the same by day and by night. What wasn't goes on changing with the phone.
    public subscript(caseInDark inDark: Bool) -> Tint {
        get {
            let seen = seen(inDark: inDark)
            return seen.housing?.color ?? original.seen(inDark: isSeenDark(inDark)).housing?.color ?? (seen.isDark ? Self.byNight : Self.byDay).color
        }
        set {
            housing?.color = newValue
            housing?.inDark?.color = newValue
            joinCases()
        }
    }

    /// The same for what is between the keys.
    public subscript(plateInDark inDark: Bool) -> Tint {
        get { Theme(seen(inDark: inDark)).plate }
        set {
            (plate, isNight) = (newValue, newValue.luminance < 0.18)
            housing?.inDark?.plate = newValue
            joinCases()
        }
    }

    /// Two cases that are alike are one.
    mutating func joinCases() {
        if let dark = housing?.inDark, dark.color == housing?.color, dark.plate == plate { housing?.inDark = nil }
    }

    // MARK: Changing one part of a color

    /// The letters' color, or that of the keys around them, as it is seen. One that was chosen is the same by day and by night.
    public subscript(capOfLetters areLetters: Bool, inDark inDark: Bool) -> Tint {
        get { (areLetters ? seen(inDark: inDark).letters : seen(inDark: inDark).sides).cap }
        set {
            // What was printed on the old color may not be seen on the new one.
            let usual = areLetters ? seen(inDark: inDark).letters.legend : seen(inDark: inDark).sides.legend
            let colors = KeyColors(cap: newValue, legend: Theme.ink(on: newValue, usual: usual))
            if areLetters { (letters, lettersInLight) = (colors, nil) } else { (sides, sidesInLight) = (colors, nil) }
            paint = nil
        }
    }

    /// What is printed on them. The keys under it stay two, and on those that aren't seen now it is only what can be read there.
    public subscript(printOfLetters areLetters: Bool, inDark inDark: Bool) -> Tint {
        get { (areLetters ? seen(inDark: inDark).letters : seen(inDark: inDark).sides).legend }
        set {
            let (isDark, made) = (isSeenDark(inDark), original)
            func print(on side: inout KeyColors, inDark: Bool) {
                let usual = (areLetters ? made.seen(inDark: inDark).letters : made.seen(inDark: inDark).sides).legend
                let isRead = inDark == isDark || newValue.contrast(with: side.cap) >= 3
                side.legend = isRead ? newValue : Theme.ink(on: side.cap, usual: usual)
            }
            if areLetters {
                if lettersInLight == nil { letters.legend = newValue } else { print(on: &letters, inDark: true); print(on: &lettersInLight!, inDark: false) }
                paint?.print = newValue
            } else {
                if sidesInLight == nil { sides.legend = newValue } else { print(on: &sides, inDark: true); print(on: &sidesInLight!, inDark: false) }
                paint?.sidePrint = newValue
            }
        }
    }

    /// What the numbers' key is called on the page after, too.
    private static func names(_ name: String) -> [String] { name == "layer" ? ["layer", "symbols"] : [name] }

    /// - Parameter name: a key, as `Theme.name(of:on:)` has it.
    public mutating func color(_ name: String, _ colors: KeyColors?) {
        for name in Self.names(name) { keys[name] = colors }
    }

    public mutating func put(_ artisan: Artisan?, on name: String) {
        for name in Self.names(name) { artisans[name] = artisan }
    }
}
