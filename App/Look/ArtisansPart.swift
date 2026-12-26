import KeyboardModel
import KeyboardViews
import SwiftUI

/// Keys made by hand, for one key at a time.
struct ArtisansPart: View {
    @Binding var style: Style
    var place: String?

    var body: some View {
        Text(place.map { "On \(ColorTarget.title(of: $0))" } ?? "Tap a key, then choose one.")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.bottom, -12)
        Tiles(narrowest: 92) {
            Tile(title: String(localized: "None"), isChosen: place != nil && chosen == nil) { put(nil) } picture: {
                Image(systemName: "circle.slash").font(.title).foregroundStyle(.secondary)
            }
            ForEach(Artisan.allCases) { artisan in
                Tile(title: artisan.title, isChosen: chosen == artisan) { put(artisan) } picture: {
                    if let picture = LookPicture.artisan(artisan) {
                        Image(uiImage: picture).resizable().aspectRatio(contentMode: .fit)
                    }
                }
            }
        }
        .disabled(place == nil)
    }

    private var chosen: Artisan? { place.flatMap { style.artisans[$0] } }

    private func put(_ artisan: Artisan?) {
        guard let place else { return }
        style.put(artisan, on: place)
    }
}
