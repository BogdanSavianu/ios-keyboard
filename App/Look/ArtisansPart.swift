import KeyboardModel
import KeyboardViews
import SwiftUI

/// Keys made by hand, for one key at a time.
struct ArtisansPart: View {
    @Binding var style: Style
    var place: String?

    var body: some View {
        Text(place.map { "On \(ColorTarget.title(of: $0))" } ?? "Tap a key above, then choose one.")
            .font(.headline)
        Tiles(narrowest: 92) {
            Tile(title: String(localized: "None"), isChosen: place != nil && chosen == nil) { put(nil) } picture: {
                Image(systemName: "circle.slash").font(.title).foregroundStyle(.secondary)
            }
            ForEach(Artisan.allCases) { artisan in
                Tile(title: artisan.title, isChosen: chosen == artisan) { put(artisan) } picture: {
                    if let picture = LookPicture.artisan(artisan) {
                        Image(uiImage: picture).resizable().aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: Artisan.radius(54) + 0.5))
                    }
                }
            }
        }
        .disabled(place == nil)
        .opacity(place == nil ? 0.5 : 1)
        if !style.artisans.isEmpty { Toggle("Letter in the corner", isOn: $style.labelsArtisans) }
    }

    private var chosen: Artisan? { place.flatMap { style.artisans[$0] } }

    private func put(_ artisan: Artisan?) {
        guard let place else { return }
        style.put(artisan, on: place)
    }
}
