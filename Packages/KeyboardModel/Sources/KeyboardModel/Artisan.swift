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
    case dusk, firefly, guardian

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
        case .guardian: "Guardian"
        }
    }

    /// Light comes through resin, and only lies on the others.
    public var isClear: Bool { self != .firefly && self != .guardian }

    /// What it types, small in its corner.
    public static let ink = Tint.white

    /// How far its picture goes on around the key, as shares of the key's height: above it because it is higher than the others, elsewhere for
    /// its shadow. The same as in `Tools/Artisans/common.py`.
    public static let room = (above: 0.2, beside: 0.12, below: 0.2)

    /// The pictures there are, by how many times wider than high they are: a letter, the wider keys of the open phone, and return.
    public static let widths = [0.83, 1.2, 1.9]

    /// The picture that has to be stretched the least.
    public static func width(for size: (width: Double, height: Double)) -> Double {
        let wanted = log(max(size.width, 1) / max(size.height, 1))
        return widths.min { abs(log($0) - wanted) < abs(log($1) - wanted) } ?? 1.2
    }

    /// How round the foot's corners are, for a height.
    public static func radius(_ height: Double) -> Double { height * 0.13 }

    /// Keys that can't have one: the space bar is too long, and the globe is iOS's to press.
    public static let refused: Set<String> = ["space", "globe"]

    /// The share of the light it takes: resin is lit from below. Nothing of it is on the print, which has to be read on many colors.
    public func shine(_ usual: Look.Shine) -> Look.Shine {
        Look.Shine(gap: usual.gap, sides: isClear ? 0.55 : 0.32, cap: isClear ? 0.24 : 0.12, print: 0)
    }
}
