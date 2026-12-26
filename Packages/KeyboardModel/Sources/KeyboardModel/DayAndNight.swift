/// Until 2026-12-26 Night and Day were two looks, one for each mode, and whoever changed something did it twice. This makes one of what was saved then.
extension Settings {
    static let same = "same"

    mutating func joinNightAndDay() {
        var one = style(Style.night.id) ?? .night
        one.join(styles.first { $0.id == Style.day.id } ?? .day)
        // White keys in the dark, or black ones in light mode, were a choice: it is always light now, or always dark. The two the other way around
        // can't be had anymore.
        switch (look, lightLook) {
        case (Style.day.id, Style.night.id): break
        case (Style.day.id, _): one.mode = .light
        case (Style.night.id, Self.same), (_, Style.night.id): one.mode = .dark
        default: break
        }
        if look == Style.day.id { look = Style.night.id }
        if lightLook == Style.day.id { lightLook = Style.night.id }
        if lightLook == Self.same || lightLook == look { lightLook = nil }
        styles.removeAll { $0.id == Style.day.id }
        keep(one)
    }
}

extension Style {
    /// What was changed on either is on both now. Where both were changed, this one's is kept. The colors of each stay what they were in its mode.
    fileprivate mutating func join(_ day: Style) {
        func take<T: Equatable>(_ part: WritableKeyPath<Style, T>) {
            if self[keyPath: part] == Style.night[keyPath: part], day[keyPath: part] != Style.day[keyPath: part] { self[keyPath: part] = day[keyPath: part] }
        }
        take(\.form)
        take(\.material)
        take(\.lettering)
        take(\.alwaysCapitals)
        take(\.spacing)
        take(\.hasKnob)
        take(\.paint)
        take(\.light)
        keys.merge(day.keys) { mine, _ in mine }
        artisans.merge(day.artisans) { mine, _ in mine }
        // Older ones were saved whole, before there were two sides.
        (isBoth, name) = (true, Style.night.name)
        lettersInLight = day.letters == letters ? nil : day.letters
        sidesInLight = day.sides == sides ? nil : day.sides

        guard var one = housing ?? day.housing else { return take(\.plate) }
        if let other = day.housing {
            (one.hasScrews, one.hasHoles, one.smiles) = (one.hasScrews || other.hasScrews, one.hasHoles || other.hasHoles, one.smiles || other.smiles)
            if one.strip.isEmpty { one.strip = other.strip }
        }
        /// A color chosen for only one of them is for both. Ours are each for its own mode.
        func both(_ mine: Tint?, _ others: Tint?, _ part: KeyPath<Housing.Dark, Tint>) -> (dark: Tint, light: Tint) {
            let (dark, light) = (Self.byNight[keyPath: part], Self.byDay[keyPath: part])
            let (a, b) = (mine == dark ? nil : mine, others == light ? nil : others)
            return (a ?? b ?? dark, b ?? a ?? light)
        }
        let (colors, plates) = (both(housing?.color, day.housing?.color, \.color), both(plate, day.plate, \.plate))
        (one.color, one.inDark) = (colors.light, Housing.Dark(color: colors.dark, plate: plates.dark))
        (housing, plate) = (one, plates.light)
        joinCases()
    }
}
