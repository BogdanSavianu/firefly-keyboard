import KeyboardCore
import KeyboardModel
import SwiftUI

/// The small keyboard of a page becomes the real one: it grows to where iOS shows that, stays there until that is drawn over it, and shrinks back to
/// its place afterwards. Nothing of ours can lie over the real one, whatever the level of its window.
@Observable final class KeyboardFlight {
    /// Where the small one is, in the window. nil while none is seen.
    fileprivate(set) var home: CGRect?
    /// Whose place that is. When the phone opens or closes, the new page comes before the old one goes.
    @ObservationIgnored fileprivate var owner: UUID?
    /// What it shows: the words, as the page has them.
    var words: [Suggestion] = []
    /// It left its place.
    private(set) var isAway = false
    /// It is where the real one is, or on its way there.
    fileprivate(set) var isThere = false
    /// It is seen. The real one isn't there yet.
    private(set) var isSeen = false
    /// Where the gray around the real one begins, as long as it is away.
    fileprivate(set) var top: Double?
    fileprivate var settings = KeyboardModel.Settings()
    @ObservationIgnored private var returns = false

    private static let way = Animation.spring(duration: 0.46, bounce: 0.06)
    /// Until something new is drawn.
    private static let frame = Duration.milliseconds(30)

    /// - Returns: once it is there, and false if there is nothing to grow from.
    func leave(with settings: KeyboardModel.Settings) async -> Bool {
        guard home != nil else { return false }
        self.settings = settings
        (isAway, isSeen, returns) = (true, true, false)
        try? await Task.sleep(for: Self.frame)
        await withCheckedContinuation { done in withAnimation(Self.way, completionCriteria: .logicallyComplete) { isThere = true } completion: { done.resume() } }
        return true
    }

    /// The real one is seen from now on.
    func land() {
        guard isThere, isSeen, !returns else { return }
        withAnimation(.easeOut(duration: 0.16)) { isSeen = false }
    }

    /// What changes while it is still seen.
    func follow(_ settings: KeyboardModel.Settings) { if isSeen { self.settings = settings } }

    /// - Parameter closes: takes the real one away, once this one is under it again.
    func comeBack(with settings: KeyboardModel.Settings, _ closes: @escaping () -> Void) {
        guard isAway else { return closes() }
        self.settings = settings
        (isSeen, returns) = (true, true)
        Task {
            try? await Task.sleep(for: Self.frame)
            closes()
            guard returns else { return }
            withAnimation(Self.way, completionCriteria: .removed) { isThere = false } completion: { [self] in if !isThere { end() } }
        }
    }

    /// At once, as when the phone is folded.
    func end() { (isAway, isThere, isSeen, top) = (false, false, false, nil) }
}

extension View {
    /// The keyboard of a page that can grow into the real one. It is gone from its place meanwhile.
    func growsIntoTheRealOne(words: [Suggestion]) -> some View { modifier(Home(words: words)) }
    /// For the whole window, over everything.
    func keyboardsFly() -> some View { modifier(Sky()) }
}

private struct Home: ViewModifier {
    var words: [Suggestion]
    @State private var id = UUID()
    @Environment(KeyboardFlight.self) private var flight

    func body(content: Content) -> some View {
        content
            .opacity(flight.isAway ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !flight.isAway { (flight.home, flight.owner) = ($0, id) } }
            .onAppear { flight.words = words }
            .onDisappear { if flight.owner == id { flight.home = nil } }
    }
}

private struct Sky: ViewModifier {
    @State private var flight = KeyboardFlight()

    func body(content: Content) -> some View {
        content.overlay { FlyingKeyboard().ignoresSafeArea() }.environment(flight)
    }
}

private struct FlyingKeyboard: View {
    @Environment(KeyboardFlight.self) private var flight
    @Environment(\.colorScheme) private var scheme

    /// What iOS leaves under a keyboard on an open phone, and above it.
    private static let (foot, head) = (16.0, 11.0)

    var body: some View {
        GeometryReader { window in
            if flight.isAway, let home = flight.home {
                // Its keyboard is narrower than the window, and says how it is held.
                let posture = Posture(width: window.size.width, isShort: false)
                let size = KeyboardPreview.size(flight.settings, posture, isDark: scheme == .dark, hasBar: true)
                let there = CGRect(x: (window.size.width - size.width) / 2, y: window.size.height - Self.foot - size.height, width: size.width, height: size.height)
                let place = flight.isThere ? there : home
                ZStack {
                    UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                        .fill(.regularMaterial)
                        .frame(height: Self.foot + size.height + Self.head)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .opacity(flight.isThere ? 1 : 0)
                    keyboard(.folded, at: place).opacity(flight.isThere ? 0 : 1)
                    keyboard(posture, at: place).opacity(flight.isThere ? 1 : 0)
                }
                .onAppear { flight.top = there.minY - Self.head }
                .onChange(of: window.size.width) { flight.end() }
            }
        }
        .opacity(flight.isSeen ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func keyboard(_ posture: Posture, at place: CGRect) -> some View {
        let size = KeyboardPreview.size(flight.settings, posture, isDark: scheme == .dark, hasBar: true)
        return KeyboardPreview(settings: flight.settings, showsBar: true, words: flight.words, showsGlobe: true, posture: posture)
            .frame(width: size.width, height: size.height)
            .scaleEffect(x: place.width / size.width, y: place.height / size.height)
            .position(x: place.midX, y: place.midY)
    }
}
