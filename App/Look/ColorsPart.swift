import KeyboardModel
import SwiftUI

/// The colors of all keys, or of one that was tapped.
struct ColorsPart: View {
    @Binding var style: Style
    @Binding var target: ColorTarget
    @State private var isPrint = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if style.hasModes {
            Panel(title: "Light or dark", columns: Style.Mode.allCases.count) { KeyChoices(values: Style.Mode.allCases, chosen: $style.mode) { $0.title } }
        }
        VStack(spacing: 8) {
            Panel(title: "Color of", columns: 6) {
                KeyGrid(columns: 3) { KeyChoices(values: targets, chosen: $target) { $0.title } }.wholeRow()
                KeyGrid(columns: 2) {
                    KeyChoices(values: [false, true], chosen: $isPrint) { $0 ? String(localized: "Print on it") : String(localized: "Key") }
                }
                .wholeRow()
                Swatches(tint: $style[target, isPrint, scheme == .dark], showsChoice: target.key != nil || !style.isPainted(target, isPrint)).padding(8).wholeRow()
                if let key = target.key, style.keys[key] != nil {
                    KeyButton(title: "Like the others", symbol: "arrow.uturn.backward") { style.color(key, nil) }.wholeRow()
                }
            }
            if target.key == nil { Note("Or tap one key.") }
        }
        if target.key == nil {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Colors across the keyboard")
                Tiles {
                    Tile(title: String(localized: "None"), isChosen: style.paint == nil) { style.paint = nil } picture: {
                        Image(systemName: "circle.slash").font(.title).foregroundStyle(.secondary)
                    }
                    ForEach(Style.made.filter { $0.paint != nil }) { made in
                        Tile(title: made.name, isChosen: style.paint?.colors == made.paint?.colors) { style.paint = made.paint } picture: {
                            if let paint = made.paint { PaintPicture(paint: paint) }
                        }
                    }
                }
            }
        }
    }

    private var targets: [ColorTarget] { [.letters, .sides] + (target.key == nil ? [] : [target]) }
}

/// As the keys have it, from left to right.
private struct PaintPicture: View {
    var paint: Paint

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<12, id: \.self) { Color(paint.color(atX: (Double($0) + 0.5) / 12, 0.5)) }
        }
        .clipShape(.rect(cornerRadius: 10))
        .padding(.vertical, 10)
    }
}

extension Style {
    /// The color of these keys, or of what is printed on them.
    fileprivate subscript(target: ColorTarget, isPrint: Bool, inDark: Bool) -> Tint {
        get {
            switch target {
            case .letters, .sides: isPrint ? self[printOfLetters: target == .letters, inDark: inDark] : self[capOfLetters: target == .letters, inDark: inDark]
            case .key(let name, let place): isPrint ? colors(of: name, at: place, inDark).legend : colors(of: name, at: place, inDark).cap
            }
        }
        set {
            switch target {
            case .letters, .sides:
                if isPrint { self[printOfLetters: target == .letters, inDark: inDark] = newValue } else { self[capOfLetters: target == .letters, inDark: inDark] = newValue }
            case .key(let name, let place):
                var colors = colors(of: name, at: place, inDark)
                if isPrint {
                    colors.legend = newValue
                } else {
                    colors = KeyColors(cap: newValue, legend: Theme.ink(on: newValue, usual: colors.legend))
                }
                color(name, colors)
            }
        }
    }

    /// Whether these keys have several colors, none of which was chosen for all.
    fileprivate func isPainted(_ target: ColorTarget, _ isPrint: Bool) -> Bool {
        guard let paint else { return false }
        return !isPrint || (target == .letters ? paint.print : paint.sidePrint) == nil
    }

    private func colors(of name: String, at place: CGPoint, _ inDark: Bool) -> KeyColors {
        keys[name] ?? seen(inDark: inDark).colors(ofLetters: name.count == 1 || name == "space", x: place.x, y: place.y)
    }
}
