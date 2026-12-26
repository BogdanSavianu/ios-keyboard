import Foundation

/// A key made by hand, of resin or carved, that takes the place of one cap in any look. The pictures are ours (`Tools/Artisans`).
public enum Artisan: String, Codable, CaseIterable, Sendable, Identifiable {
    case coral
    case fireCoral = "coral-fire"
    case sunsetCoral = "coral-sunset"
    case river
    case violetRiver = "river-violet"
    case blueRiver = "river-blue"
    case dusk, axolotl, guardian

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
        case .axolotl: "Axolotl"
        case .guardian: "Guardian"
        }
    }

    /// Light comes through resin, and only lies on the others.
    public var isClear: Bool { self != .axolotl && self != .guardian }

    /// What it types, small in its corner: white, or dark on a pale one.
    public var ink: Tint { self == .axolotl ? Tint(0x7A1C45) : .white }

    /// The pictures there are, by how many times wider than high they are: a letter, the wider keys of the open phone, and return.
    public static let widths = [0.83, 1.2, 1.9]

    /// The picture that has to be stretched the least.
    public static func width(for size: (width: Double, height: Double)) -> Double {
        let wanted = log(max(size.width, 1) / max(size.height, 1))
        return widths.min { abs(log($0) - wanted) < abs(log($1) - wanted) } ?? 1.2
    }

    /// How round their corners are, for a height.
    public static func radius(_ height: Double) -> Double { height * 0.15 }

    /// Keys that can't have one: the space bar is too long, and the globe is iOS's to press.
    public static let refused: Set<String> = ["space", "globe"]

    /// The share of the light it takes. Nothing of it is on the print, which has to be read on many colors.
    public func shine(_ usual: Look.Shine) -> Look.Shine {
        Look.Shine(gap: usual.gap, sides: isClear ? 0.3 : 0.12, cap: isClear ? 0.22 : 0.08, print: 0)
    }
}
