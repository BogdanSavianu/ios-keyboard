/// The looks that come with the keyboard. Three are built after real ones: their colors and shapes, none of their names or marks.
extension Style {
    public static let made = [night, taffy, gelato, confetti, typewriter]

    /// Black in dark mode and white in light mode. Without a case its keys lie on what iOS draws behind a keyboard.
    public static let night = Style("night", "Day & Night", letters: (0x222128, 0xE2E1E6), sides: (0x222128, 0xE2E1E6)) {
        ($0.material, $0.isBoth) = (.clearEdges, true)
        ($0.lettersInLight, $0.sidesInLight) = (day.letters, day.sides)
    }

    /// Its white half, which was a look of its own until 2026-12-26: for what was saved then.
    static let day = Style("day", "Day", letters: (0xFFFFFF, 0x1D1F22), sides: (0xF1F2F5, 0x1D1F22)) {
        ($0.material, $0.isNight) = (.clearEdges, false)
    }

    /// Pastel peach, coral, plum and blue in steps, in a case cut from many layers.
    static let taffy = Style("taffy", "Taffy", letters: (0xFBD2AC, 0x16324A), sides: (0xFBD2AC, 0x16324A), .round, .sunset) {
        let (peach, coral, plum, blue) = (Tint(0xFBD2AC), Tint(0xF5A5AE), Tint(0xDDA6D2), Tint(0x9BBDE2))
        $0.paint = Paint([peach, peach, peach, peach, coral, coral, plum, blue, blue, blue, blue], slant: 0.1, isSmooth: false)
        var housing = Housing(Tint(0xEC6C83), .layers)
        (housing.hasScrews, housing.smiles) = (true, true)
        ($0.housing, $0.plate) = (housing, Tint(0x35131F))
        $0.color("space", 0x9BBDE2, 0x16324A)
    }

    /// A pastel rainbow over a white case, or a dark one in the dark: pink in the lower left and blue in the upper right.
    static let gelato = Style("gelato", "Gelato", letters: (0xFBEDB8, 0x34303B), sides: (0xFBEDB8, 0x34303B), .sculpted, .spectrum) {
        $0.paint = Paint([0xF9C3DB, 0xFBC2C1, 0xFDD3B3, 0xFBEDB8, 0xDEF0C2, 0xC1EDDE, 0xB8E1F4].map { Tint($0) }, slant: -0.35)
        var housing = Housing(Tint(0xF6F6F8))
        housing.inDark = Housing.Dark(color: Tint(0x2C2933), plate: Tint(0x141217))
        ($0.housing, $0.plate) = (housing, Tint(0xDFDCE4))
        $0.lettering = .plain
    }

    /// Warm white keys in a lilac case, with a light along its edge, and every key that isn't a letter in a color of its own.
    static let confetti = Style("confetti", "Confetti", letters: (0xEFECE6, 0x464353), sides: (0xEFECE6, 0x464353), .round, .spectrum) {
        var housing = Housing(Tint(0x9B8AB8), .metal)
        housing.strip = [0xFF4D5E, 0xFF9A4D, 0xE9F07A, 0x6FE0B0, 0x62B8FF, 0xB07BFF, 0xFF6FCB].map { Tint($0) }
        ($0.housing, $0.plate) = (housing, Tint(0x4C4163))
        $0.lettering = .plain
        $0.color("shift", 0xF6D55C, 0x4A3B08)
        $0.color("layer", 0xF7A15E, 0x4A2508)
        $0.color("symbols", 0xF7A15E, 0x4A2508)
        $0.color("globe", 0xA98ADF, 0x24133F)
        $0.color("emoji", 0x7DCBEE, 0x0D3347)
        $0.color("return", 0xA3EBC1, 0x0E3D26)
        $0.color("delete", 0xE5606C, 0xFFFFFF)
    }

    static let typewriter = Style("typewriter", "Typewriter", letters: (0x1B1B1C, 0xF3EAD6), sides: (0x1B1B1C, 0xF3EAD6), .circle, .ember) {
        ($0.housing, $0.plate) = (Housing(Tint(0x6B4427), .wood), Tint(0x1A0F09))
        $0.lettering = .typewriter
        $0.color("return", 0x8E2A22, 0xF7E9D2)
    }

    private init(
        _ id: String, _ name: String, letters: (UInt32, UInt32), sides: (UInt32, UInt32), _ form: KeyForm = .flat, _ palette: Palette? = nil,
        _ more: (inout Style) -> Void
    ) {
        self.init(
            id: id, name: name, letters: KeyColors(cap: Tint(letters.0), legend: Tint(letters.1)),
            sides: KeyColors(cap: Tint(sides.0), legend: Tint(sides.1)))
        self.form = form
        if let palette { (light.press, light.palette) = (.ring, palette) }
        more(&self)
    }

    private mutating func color(_ key: String, _ cap: UInt32, _ legend: UInt32) {
        keys[key] = KeyColors(cap: Tint(cap), legend: Tint(legend))
    }
}
