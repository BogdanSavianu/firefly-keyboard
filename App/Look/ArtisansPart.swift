import KeyboardModel
import KeyboardViews
import SwiftUI

/// Keys made by hand, for one key at a time.
struct ArtisansPart: View {
    @Binding var style: Style
    var place: String?
    /// How many times wider than high that key is.
    var length = 1.0
    var isLocked: Bool
    /// Whether they are on every look, and which looks there are.
    @Binding var isShared: Bool
    /// Not before there is one.
    var canShare: Bool
    var gallery: [Style]
    @Environment(\.unlock) private var unlock

    var body: some View {
        Plate(columns: 1) { ShareKey(style: style, gallery: gallery, isLocked: isLocked, isOn: isLocked ? .constant(false) : $isShared, buy: buy).disabled(!canShare) }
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
        if isLocked, !style.artisans.isEmpty { Note("Yours are kept, and come back when you unlock them.").padding(.top, 8) }
        ForEach(Artisan.Kind.allCases, id: \.self) { kind in
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: LocalizedStringKey(kind.title), isLocked: isLocked)
                Tiles(narrowest: 92) {
                    ForEach(kind.artisans(on: length)) { artisan in
                        Tile(title: artisan.title(on: length), isChosen: chosen?.isSame(as: artisan, on: length) ?? false) { choose(artisan) } picture: {
                            if let picture = LookPicture.artisan(artisan, on: length) {
                                Image(uiImage: picture).resizable().aspectRatio(contentMode: .fit)
                            }
                        }
                    }
                }
            }
        }
        .disabled(place == nil)
    }

    private var chosen: Artisan? { isLocked ? nil : place.flatMap { style.artisans[$0] } }

    private func buy() { unlock(.artisan(on: style)) { isShared = true } }

    private func choose(_ artisan: Artisan) {
        guard isLocked, let place else { return put(artisan) }
        var wanted = style
        wanted.put(artisan, on: place)
        unlock(.artisan(on: wanted)) { put(artisan) }
    }

    private func put(_ artisan: Artisan?) {
        guard let place else { return }
        style.put(artisan, on: place)
    }
}
