import CoreText
import UIKit
import os

/// Small pictures of the emoji on screen.
///
/// Of every emoji drawn as text, iOS keeps a large picture with the font that all text shares, 112 KB each in the simulator,
/// and nothing public empties that: scrolling through the panel took the keyboard to 102 MB, where a phone may end it. So
/// they are drawn with a copy of the font that is let go after a few, with all it kept. The idea is Hex's.
final class EmojiPictures {
    static let side = 38.0
    private nonisolated static let fontSize = 33.0
    /// More than any posture shows at once.
    private static let most = 110
    private static let drawnPerFont = 32

    private let scale: Double
    private var pictures: [String: (image: CGImage, used: Int)] = [:]
    private var uses = 0
    private var font: UIFont?
    private var drawnWithFont = 0

    init(scale: Double) { self.scale = max(scale, 1) }

    var count: Int { pictures.count }

    func picture(of emoji: String) -> CGImage? {
        uses += 1
        if let image = pictures[emoji]?.image {
            pictures[emoji]?.used = uses
            return image
        }
        guard let image = autoreleasepool(invoking: { draw(emoji) }) else { return nil }
        pictures[emoji] = (image, uses)
        if pictures.count > Self.most, let oldest = pictures.min(by: { $0.value.used < $1.value.used }) {
            pictures[oldest.key] = nil
        }
        return image
    }

    /// The copy of the font goes once a page is drawn; the pictures stay.
    func rest() { (font, drawnWithFont) = (nil, 0) }

    func empty() {
        rest()
        pictures = [:]
    }

    private func draw(_ emoji: String) -> CGImage? {
        if drawnWithFont >= Self.drawnPerFont { rest() }
        let font = font ?? Self.copyOfFont() ?? Self.sharedFont()
        self.font = font
        drawnWithFont += 1
        let text = NSAttributedString(string: emoji, attributes: [.font: font])
        let size = text.size()
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: Self.side, height: Self.side), format: format).image { _ in
            text.draw(at: CGPoint(x: (Self.side - size.width) / 2, y: (Self.side - size.height) / 2))
        }.cgImage
    }

    // MARK: The font

    private nonisolated static let name = "AppleColorEmoji"

    /// Without a copy emoji still come, but the shared font keeps what it draws: scrolling through all took 102 MB.
    private nonisolated static func sharedFont() -> UIFont {
        #if DEBUG || MEASURE
            Logger(subsystem: "dev.savianu.keyboard", category: "speed").error("no copy of the emoji font")
        #endif
        return .systemFont(ofSize: fontSize)
    }

    /// The font's file, mapped into memory and so not counted as ours.
    private nonisolated(unsafe) static let file: NSData? = {
        let shared = CTFontCreateWithName(name as CFString, 12, nil)
        guard let url = CTFontCopyAttribute(shared, kCTFontURLAttribute) as? URL else { return nil }
        return try? NSData(contentsOf: url, options: .alwaysMapped)
    }()

    nonisolated static func copyOfFont() -> UIFont? {
        guard let file, let faces = CTFontManagerCreateFontDescriptorsFromData(file) as? [CTFontDescriptor],
            let face = faces.first(where: { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String == name })
        else { return nil }
        return CTFontCreateWithFontDescriptor(face, fontSize, nil) as UIFont
    }
}
