import KeyboardModel
import KeyboardViews
import SwiftUI

/// Puts the artisans of this look on every look. It has a piece of each keyboard on it, where one sees them arrive.
struct ShareKey: View {
    var style: Style
    var gallery: [Style]
    var isLocked: Bool
    @Binding var isOn: Bool
    var buy: () -> Void

    var body: some View {
        Toggle("On every keyboard", isOn: Binding { isOn } set: { if isLocked { buy() } else { isOn = $0 } }).toggleStyle(Look(pieces: pieces, artisan: artisan, isLocked: isLocked))
    }

    /// One of those it has, to show what goes along.
    private var artisan: Artisan? { style.artisans.min { $0.key < $1.key }?.value }

    /// As many as there is room for. This look is always among them.
    private var pieces: [(style: Style, isThis: Bool)] {
        var shown = Array(gallery.prefix(5))
        if !shown.contains(where: { $0.id == style.id }) { shown = shown.dropLast(shown.count == 5 ? 1 : 0) + [style] }
        return shown.map { $0.id == style.id ? (style, true) : ($0, false) }
    }

    private struct Look: ToggleStyle {
        var pieces: [(style: Style, isThis: Bool)]
        var artisan: Artisan?
        var isLocked: Bool

        func makeBody(configuration: Configuration) -> some View {
            Button { configuration.isOn.toggle() } label: {
                VStack(spacing: 7) {
                    HStack(spacing: 7) {
                        ForEach(Array(pieces.enumerated()), id: \.element.style.id) { place, piece in
                            Piece(style: piece.style, artisan: piece.isThis || configuration.isOn && piece.style.takesArtisans ? artisan : nil, delay: Double(place) * 0.06)
                                .opacity(piece.isThis || piece.style.takesArtisans || !configuration.isOn ? 1 : 0.45)
                        }
                    }
                    HStack(spacing: 6) {
                        if isLocked { Image(systemName: "lock.fill").foregroundStyle(.secondary).accessibilityLabel("Locked") }
                        Text("On every keyboard")
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(.top, 2)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(KeyStyle(isOn: configuration.isOn, share: 0.4))
            .accessibilityRepresentation { Toggle(isLocked ? "On every keyboard, locked" : "On every keyboard", isOn: configuration.$isOn) }
        }
    }
}

/// Three keys of a look on what lies between them. The one in the middle makes room for an artisan.
private struct Piece: View {
    var style: Style
    var artisan: Artisan?
    var delay: Double
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static let height = 27.0

    var body: some View {
        let seen = style.seen(inDark: scheme == .dark)
        HStack(spacing: 1.5) {
            key("", seen)
            ZStack {
                key("s", seen).opacity(artisan == nil ? 1 : 0)
                if let artisan, let picture = LookPicture.artisan(artisan, ratio: 0.83) {
                    // The picture has room around it for its shadow.
                    Image(uiImage: picture).resizable().scaledToFill().frame(width: Self.height * 0.83, height: Self.height).scaleEffect(1.16)
                        .transition(reducesMotion ? .opacity : .offset(y: -Self.height).combined(with: .scale(scale: 1.5)).combined(with: .opacity))
                }
            }
            key("", seen)
        }
        // The keys at the sides are cut: the keyboard goes on there.
        .frame(minWidth: 0, maxWidth: 62)
        .frame(height: 37)
        .background(Color(seen.plate ?? (seen.isDark ? Tint(0x09080B) : Tint(0xE4E5EA))))
        .clipShape(.rect(cornerRadius: 7, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.7) }
        .animation(.spring(duration: 0.4, bounce: 0.3).delay(artisan == nil ? 0 : delay), value: artisan)
    }

    @ViewBuilder private func key(_ letter: String, _ seen: Style) -> some View {
        if let picture = LookPicture.key(style.alwaysCapitals ? letter.uppercased() : letter, in: seen, height: Self.height, scale: scale) { Image(uiImage: picture) }
    }
}
