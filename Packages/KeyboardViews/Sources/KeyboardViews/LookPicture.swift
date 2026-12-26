import KeyboardCore
import KeyboardModel
import UIKit

/// Parts of a look as small pictures, to choose them by.
public enum LookPicture {
    /// One letter's key.
    /// - Parameter height: how high it is drawn, in points.
    public static func key(_ letter: String, in style: Style, height: Double, scale: Double) -> UIImage? {
        let metrics = Metrics(.folded, split: false)
        let theme = Theme(style)
        let (form, name) = (style.form, letter)
        let drawn = form.drawn(Rect(x: 0, y: 0, width: 36, height: metrics.keyHeight), metrics, narrowest: 36)
        let shape = form.shape(style.material, metrics)
        let radius = form.radius(drawn.height, usual: drawn.height, metrics)
        let colors = theme.keys[name] ?? theme.colors(of: Key(.character(letter)), on: .letters, x: 0.35, y: 0.3)
        let print = Print(
            KeyFace(content: .letter(letter)), letterSize: metrics.letterSize * form.printSize, labelSize: metrics.labelSize,
            top: CGSize(width: drawn.width - 2 * shape.side, height: drawn.height - shape.top - shape.bottom), style: style)
        let cap = Cap(
            size: CGSize(width: drawn.width, height: drawn.height), print: print, isDimmed: false, colors: colors, opacity: Look.opacity(style.material),
            form: form, shape: shape, isDark: theme.isDark, radius: radius)
        var caps = Caps()
        caps.scale = scale * height / metrics.keyHeight
        guard let blank = caps.blank(of: cap) else { return nil }
        let room = CGRect(origin: .zero, size: cap.size)
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (caps.scale, false)
        let picture = UIGraphicsImageRenderer(size: cap.size, format: format).image { _ in
            UIImage(cgImage: blank).draw(in: room)
            if let print = caps.print(of: cap) { UIImage(cgImage: print.picture).draw(in: print.frame) }
        }
        return picture.cgImage.map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    /// A piece of a case.
    public static func housing(_ housing: Housing, size: CGSize) -> UIImage? {
        var plain = housing
        plain.hasScrews = false
        return Case.picture(plain, size: size, around: nil, radius: 12).map { UIImage(cgImage: $0, scale: Double($0.width) / size.width, orientation: .up) }
    }

    /// With its shadow, and the room that has.
    public static func artisan(_ artisan: Artisan) -> UIImage? { ArtisanPicture.made(artisan, ratio: 1.2).map(UIImage.init(cgImage:)) }
}
