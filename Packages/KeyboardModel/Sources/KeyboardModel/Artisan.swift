import Foundation

/// A key made by hand, of resin or carved, that takes the place of one cap. It stands on the foot of a usual key and is a little higher.
/// The pictures are ours (`Tools/Artisans`).
public enum Artisan: String, Codable, CaseIterable, Sendable, Identifiable {
    case coral
    case fireCoral = "coral-fire"
    case sunsetCoral = "coral-sunset"
    case river
    case violetRiver = "river-violet"
    case blueRiver = "river-blue"
    case dusk, firefly, dragon
    case burger, pizza, hotdog, sushi, avocado, waffle, pie, cake, donut
    case iceCream = "icecream"
    case watermelon, citrus

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .coral: "Coral"
        case .fireCoral: "Fire coral"
        case .sunsetCoral: "Sunset coral"
        case .river: "River"
        case .violetRiver: "Violet river"
        case .blueRiver: "Blue river"
        case .dusk: "Dusk"
        case .firefly: "Firefly"
        case .dragon: "Dragon"
        case .burger: "Burger"
        case .pizza: "Pizza"
        case .hotdog: "Hot dog"
        case .sushi: "Sushi"
        case .avocado: "Avocado toast"
        case .waffle: "Waffle"
        case .pie: "Cherry pie"
        case .cake: "Cake"
        case .donut: "Donut"
        case .iceCream: "Ice cream"
        case .watermelon: "Watermelon"
        case .citrus: "Citrus"
        }
    }

    /// Light comes through resin, and only lies on the others.
    public var isClear: Bool {
        switch self {
        case .coral, .fireCoral, .sunsetCoral, .river, .violetRiver, .blueRiver, .dusk, .dragon: true
        default: false
        }
    }

    /// Made of pieces, or of one body, that nobody would cut in the middle.
    public var staysWhole: Bool {
        switch self {
        case .dragon, .sushi, .avocado, .waffle, .pie, .cake, .donut, .iceCream, .citrus: true
        default: false
        }
    }

    /// How far its picture goes on around the key, as shares of the key's height: above it because it is higher than the others, elsewhere for
    /// its shadow. The same as in `Tools/Artisans/common.py`.
    public static let room = (above: 0.2, beside: 0.12, below: 0.2)

    /// The pictures there are, by how many times wider than high they are: from a letter of the split keyboard to the space bar of the open phone.
    /// A longer one has more in it. The same as in `Tools/Artisans/artisans.py`.
    public var widths: [Double] {
        switch self {
        case .dragon: [0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.35, 1.55, 1.75, 2, 2.3, 2.7, 3.2, 3.8, 4.6, 5.5, 6.7, 8.2, 11]
        // Out of others the river itself might be cut.
        case .river, .violetRiver, .blueRiver: [0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.35, 1.55, 1.9, 2.3, 2.7, 3.2, 3.9, 5.5, 11]
        // Beside the creature there is nothing to cut on a key this narrow.
        case .firefly: [0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.9, 3.2, 5.5, 11]
        case _ where staysWhole: [0.6, 0.7, 0.8, 0.92, 1.08, 1.26, 1.47, 1.72, 2, 2.34, 2.74, 3.2, 3.75, 4.4, 5.15, 6.05, 7.1, 8.3, 9.6, 11]
        default: [0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.9, 3.2, 5.5, 11]
        }
    }

    /// Nobody sees that something is stretched this much.
    public static let little = 1.085

    /// The picture for a key that is this many times wider than high: the nearest, or, when that is too far off, the next longer one, out of
    /// which something is cut. Of a dragon or a donut nothing can be cut out, so there are more of those. On a key longer than all, part of the longest
    /// comes twice.
    public func picture(for ratio: Double) -> Double {
        let nearest = widths.min { abs(log($0 / ratio)) < abs(log($1 / ratio)) } ?? 1.2
        if staysWhole || abs(log(nearest / ratio)) <= log(Self.little) { return nearest }
        return widths.first { $0 > ratio } ?? nearest
    }

    /// Only its long body gets a little longer or shorter, not its head.
    public func isPulled(_ width: Double) -> Bool { self == .dragon && width > 1.6 }

    /// How long one wave of its body is on the longest key, or one piece, as a share of the height: a longer one has whole ones more.
    public var wave: Double? {
        switch self {
        case .dragon: 1.067
        case .donut, .citrus: 1
        case .iceCream: 11.0 / 13
        default: nil
        }
    }

    /// How much at the left is one thing, and stays whole, as a share of the height.
    public var head: Double {
        switch self {
        case .dragon: 0.95
        case .firefly: 0.86
        default: 0.3
        }
    }

    /// How round the foot's corners are, for a height.
    public static func radius(_ height: Double) -> Double { height * 0.13 }

    /// Keys that can't have one: the globe is iOS's to press.
    public static let refused: Set<String> = ["globe"]

    /// The share of the light it takes: resin is lit from below.
    public func shine(_ usual: Look.Shine) -> Look.Shine {
        Look.Shine(gap: usual.gap, sides: isClear ? 0.55 : 0.32, cap: isClear ? 0.24 : 0.12, print: 0)
    }
}
