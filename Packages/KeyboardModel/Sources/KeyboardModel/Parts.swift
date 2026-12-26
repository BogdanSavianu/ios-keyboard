import Foundation

/// What can be put back alone: each section of the app, and each part of a look.
extension Settings {
    public enum Part: CaseIterable, Sendable {
        case rows, tools, hotkeys, clipboard, text, keys, feel
    }

    public mutating func reset(_ part: Part) {
        let usual = Settings()
        switch part {
        case .rows:
            (suggests, showsTools) = (usual.suggests, usual.showsTools)
            (showsNumberRow, showsNumbersOnLetters) = (usual.showsNumberRow, usual.showsNumbersOnLetters)
        case .tools: tools = usual.tools
        case .hotkeys: hotkeys = usual.hotkeys
        case .clipboard:
            // How often it was emptied only ever goes up.
            let clears = clipboard.clears
            clipboard = usual.clipboard
            clipboard.clears = clears
        case .text:
            (corrects, capitalizes) = (usual.corrects, usual.capitalizes)
            (doubleSpacePeriod, smartPunctuation) = (usual.doubleSpacePeriod, usual.smartPunctuation)
        case .keys: (spacing, split, spaceText) = (usual.spacing, usual.split, usual.spaceText)
        case .feel: (sound, feel, feelStrength) = (usual.sound, usual.feel, usual.feelStrength)
        }
    }

    public func isUsual(_ part: Part) -> Bool {
        var other = self
        other.reset(part)
        return other == self
    }

    // MARK: Choosing a look

    /// Night and Day belong together until somebody chooses otherwise: whoever takes another look wants to see it in light mode too.
    public mutating func wear(_ id: String) {
        guard id != look else { return }
        if look == Style.night.id, lightLook == Style.day.id { lightLook = nil }
        if id == Style.night.id, lightLook == nil { lightLook = Style.day.id }
        look = id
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

    public mutating func reset(_ part: Part) {
        let original = original
        switch part {
        case .housing: (housing, plate, isNight) = (original.housing, original.plate, original.isNight)
        case .keys: (form, material, lettering, isCapital) = (original.form, original.material, original.lettering, original.isCapital)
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
