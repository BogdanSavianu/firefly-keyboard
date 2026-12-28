import KeyboardModel
import KeyboardViews
import SwiftUI

/// Keys made by hand, for one key at a time.
struct ArtisansPart: View {
    @Binding var style: Style
    var place: String?

    var body: some View {
        HStack {
            Text(place.map { "On \(ColorTarget.title(of: $0))" } ?? "Tap a key, then choose one.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Remove") { put(nil) }
                .buttonStyle(SmallKeyStyle())
                // Its place stays, so that nothing moves under the finger.
                .opacity(chosen == nil ? 0 : 1)
                .disabled(chosen == nil)
                .accessibilityHidden(chosen == nil)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, -12)
        ForEach(Artisan.Kind.allCases, id: \.self) { kind in
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: LocalizedStringKey(kind.title))
                Tiles(narrowest: 92) {
                    ForEach(kind.artisans) { artisan in
                        Tile(title: artisan.title, isChosen: chosen == artisan) { put(artisan) } picture: {
                            if let picture = LookPicture.artisan(artisan) {
                                Image(uiImage: picture).resizable().aspectRatio(contentMode: .fit)
                            }
                        }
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
