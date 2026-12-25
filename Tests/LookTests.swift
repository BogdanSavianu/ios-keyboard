import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// Pictures of the keyboard to look at: Tools/look <simulator id> <folder>.
/// Inside the other suite, so that they wait for each other: some of those measure time.
extension ViewTests {
    @MainActor @Suite struct LookTests {
        private nonisolated static let folder = ProcessInfo.processInfo.environment["LOOK_DIR"]

        private struct Look {
            var name: String
            var width = 452.0
            var isShort = false
            var change: (inout Settings) -> Void = { _ in }
        }

        @Test(.enabled(if: folder != nil)) func draw() throws {
            let folder = try #require(Self.folder)
            func light(_ settings: inout Settings) { settings.appearance = .light }
            func dark(_ settings: inout Settings) { settings.appearance = .dark }
            let looks = [
                Look(name: "dark", change: dark), Look(name: "light", change: light),
                Look(name: "open", width: 669, change: dark), Look(name: "turned", width: 801, change: dark),
                Look(name: "turned-light", width: 801, change: light),
                Look(name: "dark-solid") { dark(&$0); $0.material = .solid }, Look(name: "light-solid") { light(&$0); $0.material = .solid },
                Look(name: "dark-clear") { dark(&$0); $0.material = .clear }, Look(name: "light-clear") { light(&$0); $0.material = .clear },
                Look(name: "dark-accents") { dark(&$0); $0.accentKeys = true }, Look(name: "light-accents") { light(&$0); $0.accentKeys = true },
                Look(name: "dark-wave") { dark(&$0); $0.light.background = .wave }, Look(name: "light-wave") { light(&$0); $0.light.background = .wave },
            ]
            for look in looks {
                var settings = Settings()
                settings.capitalizes = false
                look.change(&settings)
                let view = KeyboardView(document: Nowhere(), settings: settings)
                view.frame = CGRect(x: 0, y: 0, width: look.width, height: 200)
                view.layoutIfNeeded()
                view.frame.size.height = view.board.metrics.keysHeight
                var pictures = [view.picture()]
                let word = ["c", "h", "o", "w"]
                if ["dark", "light"].contains(look.name) {
                    for age in [0.008, 0.05, 0.1, 0.17, 0.25, 0.4, 0.6] { pictures.append(view.picture(pressed: ["g"], age: age)) }
                }
                if ["dark", "light"].contains(look.name) {
                    for name in ["i", "a"] {
                        let frame = view.board.grid.rows.joined().first { $0.key.label == name }!.frame
                        view.board.fingers.land(1, x: frame.midX, y: frame.midY, at: 1)
                        view.board.fingers.tick(2)
                        pictures.append(view.picture())
                        view.board.fingers.lift(1, x: frame.midX, y: frame.midY, at: 2.1)
                    }
                }
                pictures.append(view.picture(pressed: word, apart: 0.12, age: 0.03))
                for (place, picture) in pictures.enumerated() {
                    let data = try #require(picture?.pngData())
                    try data.write(to: URL(filePath: "\(folder)/\(look.name)-\(place).png"))
                }
            }
        }

        /// The contrast test in the model works with numbers; this looks at the drawn letter and the key around it, in the brightest
        /// moment of a press.
        @Test(arguments: Settings.Material.allCases) func aLitLetterIsReadable(_ material: Settings.Material) throws {
            for appearance in [Settings.Appearance.dark, .light] {
                var settings = Settings()
                (settings.capitalizes, settings.appearance, settings.material, settings.light.strength) = (false, appearance, material, 1)
                for palette in Palette.allCases {
                    settings.light.palette = palette
                    let view = KeyboardView(document: Nowhere(), settings: settings)
                    view.frame = CGRect(x: 0, y: 0, width: 452, height: 224)
                    let picture = try #require(view.picture(pressed: ["h"], scale: 2)?.cgImage)
                    let key = view.board.grid.rows.joined().first { $0.key.label == "h" }!.frame
                    // The top of the key: its middle has the letter, its corners do not.
                    let print = Self.luminances(picture, CGRect(x: key.midX - 7, y: key.midY - 12, width: 14, height: 20), scale: 2)
                    let cap = Self.luminances(picture, CGRect(x: key.x + 6, y: key.y + 6, width: 5, height: 8), scale: 2)
                    let isDark = appearance == .dark
                    let letter = isDark ? print[print.count * 97 / 100] : print[print.count * 3 / 100]
                    let around = cap[cap.count / 2]
                    let contrast = (max(letter, around) + 0.05) / (min(letter, around) + 0.05)
                    #expect(contrast >= 4.5, "\(appearance) \(material) \(palette): \(contrast)")
                }
            }
        }

        /// How bright each dot in this part of the picture is, sorted.
        private static func luminances(_ picture: CGImage, _ part: CGRect, scale: Double) -> [Double] {
            let part = CGRect(x: part.minX * scale, y: part.minY * scale, width: part.width * scale, height: part.height * scale).integral
            guard let cut = picture.cropping(to: part) else { return [] }
            var bytes = [UInt8](repeating: 0, count: cut.width * cut.height * 4)
            bytes.withUnsafeMutableBytes {
                CGContext(
                    data: $0.baseAddress, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: cut.width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
            }
            return stride(from: 0, to: bytes.count, by: 4).map {
                Tint(Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255).luminance
            }.sorted()
        }

        private final class Nowhere: TextDocument {
            var textBeforeInput: String? { "" }
            var textAfterInput: String? { "" }
            func insert(_ text: String) {}
            func deleteBackward(_ count: Int) {}
            func moveCursor(by offset: Int) {}
        }
    }
}
