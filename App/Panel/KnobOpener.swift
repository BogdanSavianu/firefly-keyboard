import KeyboardViews
import SwiftUI

/// The knob of a page that is open: large, over the page, which is out of focus meanwhile. In the page itself nobody could tell a finger that turns
/// from one that scrolls.
@Observable final class KnobOpener {
    struct Open {
        var id: UUID
        var face: KnobFace
        /// The middle of the small one, in the window.
        var place: CGPoint
        var example: AnyView?
        var turned: (Double) -> Void
    }

    var open: Open?
    /// The large one, once it is there.
    @ObservationIgnored weak var knob: KnobView?
    /// What an example has to do before it goes.
    @ObservationIgnored var closes: (() -> Void)?
    @ObservationIgnored private var closing: Task<Void, Never>?

    func show(_ new: Open) {
        closing?.cancel()
        withAnimation(.spring(duration: 0.34, bounce: 0.18)) { open = new }
    }

    /// The finger that opened it is gone. If it turned it, that was all, and the last amount can still be read for a moment. Else it stays until
    /// somebody taps beside it.
    func letGo(hasTurned: Bool) {
        guard hasTurned else { return }
        closing = Task {
            guard (try? await Task.sleep(for: .seconds(0.7))) != nil, knob?.isTurning != true else { return }
            close()
        }
    }

    func close() {
        guard open != nil else { return }
        closing?.cancel()
        withAnimation(.spring(duration: 0.26, bounce: 0)) { open = nil }
        let last = closes
        closes = nil
        last?()
    }
}

extension View {
    /// For a page with knobs, around what scrolls.
    func opensKnobs() -> some View { modifier(OpensKnobs()) }
}

private struct OpensKnobs: ViewModifier {
    @State private var opener = KnobOpener()
    @Environment(KeyboardFlight.self) private var flight
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func body(content: Content) -> some View {
        let isOpen = opener.open != nil
        content
            .blur(radius: isOpen ? 9 : 0)
            .opacity(isOpen ? 0.35 : 1)
            .accessibilityHidden(isOpen)
            .overlay {
                GeometryReader { page in
                    if let open = opener.open {
                        // Above a keyboard that is on its way, and not only once it is there.
                        let height = min(page.size.height, flight.top.map { $0 - page.frame(in: .global).minY } ?? .infinity)
                        KnobPage(open: open, size: CGSize(width: page.size.width, height: height))
                            .frame(height: height)
                            .transition(reducesMotion ? .opacity : .scale(scale: 0.4, anchor: anchor(open.place, page.frame(in: .global))).combined(with: .opacity))
                    }
                }
                .ignoresSafeArea(flight.isAway ? .keyboard : [], edges: .bottom)
            }
            .environment(opener)
            .onDisappear { opener.close() }
    }

    private func anchor(_ place: CGPoint, _ page: CGRect) -> UnitPoint {
        UnitPoint(x: (place.x - page.minX) / max(page.width, 1), y: (place.y - page.minY) / max(page.height, 1))
    }
}

private struct KnobPage: View {
    var open: KnobOpener.Open
    var size: CGSize
    @Environment(KnobOpener.self) private var opener

    var body: some View {
        // On a closed phone that is turned there is no height for one under the other.
        let isLow = size.height < 430
        let layout = isLow ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 20))
        ZStack {
            Color.clear.contentShape(.rect).onTapGesture { opener.close() }.accessibilityHidden(true)
            layout {
                if let example = open.example { example.frame(maxWidth: 560) }
                VStack(spacing: 6) {
                    LargeKnob(face: open.face, turned: open.turned, opener: opener).frame(width: isLow ? 150 : 196, height: isLow ? 150 : 196)
                    VStack(spacing: 2) {
                        Text(open.face.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text(open.face.text).font(.title2.weight(.semibold)).monospacedDigit().contentTransition(.opacity)
                    }
                    .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { opener.close() }
        // Folded or turned, the page is another one. Lower it is only while the keyboard is open.
        .onChange(of: size.width) { opener.close() }
    }
}
