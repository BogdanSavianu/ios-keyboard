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
        case .keys: (split, spaceText) = (usual.split, usual.spaceText)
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
        case .housing: (housing, plate, isNight) = (original.housing, original.plate, original.isNight)
        case .keys:
            (form, material, spacing) = (original.form, original.material, original.spacing)
            (lettering, alwaysCapitals) = (original.lettering, original.alwaysCapitals)
        case .colors: (letters, sides, paint, keys) = (original.letters, original.sides, original.paint, original.keys)
        case .artisans: (artisans, labelsArtisans) = (original.artisans, original.labelsArtisans)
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

    /// None takes it away. What lies between the keys stays as it was seen, and our own case comes back as it was.
    /// - Parameter inDark: whether the phone is dark, and so is what is seen.
    public mutating func setCase(_ finish: Housing.Finish?, inDark: Bool) {
        guard let finish else {
            self = seen(inDark: inDark)
            housing = nil
            return
        }
        if housing != nil { return housing!.finish = finish }
        if let made = original.housing, plate == original.seen(inDark: inDark).plate {
            (housing, plate, isNight) = (made, original.plate, original.isNight)
            housing!.finish = finish
        } else {
            let color = self[caseInDark: inDark]
            if plate == nil { plate = Theme(self).plate }
            housing = Housing(color, finish)
        }
    }

    /// The case's color, or the one it would have. One that was chosen is the same by day and by night, and what is around it stays as it was
    /// seen then.
    public subscript(caseInDark inDark: Bool) -> Tint {
        get {
            seen(inDark: inDark).housing?.color ?? original.seen(inDark: inDark).housing?.color ?? (isDark ? Tint(0x55555C) : Tint(0xF6F6F4))
        }
        set {
            self = seen(inDark: inDark)
            housing?.color = newValue
        }
    }

    /// The same for what is between the keys.
    public subscript(plateInDark inDark: Bool) -> Tint {
        get { Theme(seen(inDark: inDark)).plate }
        set {
            self = seen(inDark: inDark)
            (plate, isNight) = (newValue, newValue.luminance < 0.18)
        }
    }

    // MARK: Changing one part of a color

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
