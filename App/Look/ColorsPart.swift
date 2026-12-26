import KeyboardModel
import SwiftUI

/// The colors of all keys, or of one that was tapped.
struct ColorsPart: View {
    @Binding var style: Style
    @Binding var target: ColorTarget
    @State private var isPrint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Which keys", selection: $target) {
                Text("Letters").tag(ColorTarget.letters)
                Text("Other keys").tag(ColorTarget.sides)
                if let key = target.key { Text(ColorTarget.title(of: key)).tag(target) }
            }
            .pickerStyle(.segmented)
            if target.key == nil { Text("Or tap one key.").font(.footnote).foregroundStyle(.secondary) }
            Picker("Part of the key", selection: $isPrint) {
                Text("Key").tag(false)
                Text("Print on it").tag(true)
            }
            .pickerStyle(.segmented)
            Swatches(tint: $style[target, isPrint], showsChoice: target.key != nil || !style.isPainted(target, isPrint))
            if let key = target.key, style.keys[key] != nil {
                Button("Like the others", systemImage: "arrow.uturn.backward") { style.color(key, nil) }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
        if target.key == nil {
            VStack(alignment: .leading, spacing: 10) {
                Text("Colors across the keyboard").font(.headline)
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
    fileprivate subscript(target: ColorTarget, isPrint: Bool) -> Tint {
        get {
            let colors = colors(of: target)
            return isPrint ? colors.legend : colors.cap
        }
        set {
            var colors = colors(of: target)
            if isPrint {
                colors.legend = newValue
            } else {
                colors.cap = newValue
                // What was printed on the old color may not be seen on the new one.
                colors.legend = Theme.ink(on: newValue, usual: colors.legend)
            }
            switch target {
            case .letters:
                letters = colors
                if isPrint { paint?.print = newValue } else { paint = nil }
            case .sides:
                sides = colors
                if isPrint { paint?.sidePrint = newValue } else { paint = nil }
            case .key(let name, _): color(name, colors)
            }
        }
    }

    /// Whether these keys have several colors, none of which was chosen for all.
    fileprivate func isPainted(_ target: ColorTarget, _ isPrint: Bool) -> Bool {
        guard let paint else { return false }
        return !isPrint || (target == .letters ? paint.print : paint.sidePrint) == nil
    }

    private func colors(of target: ColorTarget) -> KeyColors {
        switch target {
        case .letters: letters
        case .sides: sides
        case .key(let name, let place): keys[name] ?? self.colors(ofLetters: name.count == 1 || name == "space", x: place.x, y: place.y)
        }
    }
}
