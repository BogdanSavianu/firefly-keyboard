import KeyboardCore
import KeyboardModel
import SwiftUI

/// Swiped from side to side. The keyboards beside the one in the middle look in from the edges.
struct LookPager: View {
    /// With the look that is in the middle, worn or not.
    var settings: KeyboardModel.Settings
    var gallery: [Style]
    /// Whether the one in the middle shows its light by itself.
    var plays = false
    var words: [Suggestion]
    /// Called with the one that was swiped to.
    var wear: (String) -> Void
    @State private var shown: String?
    @State private var isMoving = false
    @State private var width = 0.0
    @Environment(\.colorScheme) private var scheme

    init(
        settings: KeyboardModel.Settings, gallery: [Style]? = nil, plays: Bool = false, words: [Suggestion] = KeyboardPreview.greetings, wear: @escaping (String) -> Void
    ) {
        (self.settings, self.gallery) = (settings, gallery ?? settings.gallery)
        (self.plays, self.words, self.wear) = (plays, words, wear)
        _shown = State(initialValue: settings.look)
    }

    var body: some View {
        Color.clear
            .frame(height: tallest)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
            // Only once it is known how wide they are, or it may stay at the first one while another is worn.
            .overlay { if width > 0 { keyboards } }
    }

    private var keyboards: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(gallery) { style in
                        KeyboardPreview(
                            settings: wearing(style), label: style.name, showsBar: true, words: words, plays: plays && !isMoving && style.id == settings.look)
                            .frame(width: page)
                            .frame(maxHeight: .infinity)
                            .scrollTransition(.interactive) { content, phase in
                                content.opacity(phase.isIdentity ? 1 : 0.55).scaleEffect(phase.isIdentity ? 1 : 0.92)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max((width - page) / 2, 0), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $shown, anchor: .center)
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in
                isMoving = phase != .idle
                if !isMoving { settle() }
            }
            // When the phone folds, others pass the middle too. Only a swipe chooses.
            .onChange(of: shown) { if isMoving { settle() } }
            // Also when the worn one was deleted.
            .onChange(of: settings.look, initial: true) { _, look in if shown != look { shown = look } }
            .frame(height: tallest)
            // Wider or narrower, as when the phone unfolds, the same place shows another keyboard. The first one begins a margin too far right.
            .onChange(of: page, initial: true) { Task { reader.scrollTo(settings.look, anchor: .center) } }
        }
        // The neighbors fade before they are under the bars.
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                startPoint: .leading, endPoint: .trailing)
        }
    }

    private func settle() { if let shown, shown != settings.look { wear(shown) } }

    private var page: Double { max(min(width * 0.86, Posture.folded.usualWidth), 1) }

    /// All pages are as high as the highest keyboard: nothing under them moves.
    private var tallest: Double {
        gallery.map {
            let real = KeyboardPreview.size(wearing($0), isDark: scheme == .dark, hasBar: true)
            return (real.height * min(page / real.width, 1)).rounded(.up)
        }.max() ?? 260
    }

    private func wearing(_ style: Style) -> KeyboardModel.Settings {
        var settings = settings
        (settings.look, settings.lightLook) = (style.id, nil)
        return settings
    }
}
