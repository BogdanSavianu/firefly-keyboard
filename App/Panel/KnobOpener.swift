import KeyboardViews
import SwiftUI

/// The knob of a page that is held, or was tapped: larger, where it is, over the page, which is out of focus meanwhile.
@Observable final class KnobOpener {
    struct Open {
        /// Each time it opens it is another one, also from the same knob.
        let number = UUID()
        var id: UUID
        var face: KnobFace
        /// How large the small one is, and its middle, in the window.
        var size: Double
        var place: CGPoint
        var example: AnyView?
        var turned: (Double) -> Void
    }

    var open: Open?
    /// It is large, or on its way there. Else it goes back to where it came from.
    private(set) var isGrown = false
    @ObservationIgnored private(set) var isClosing = false
    /// The one in the page, which has the finger that opened it, and the one that is seen.
    @ObservationIgnored weak var small: KnobView?
    @ObservationIgnored weak var large: KnobView? { didSet { small?.twin = large } }
    /// What an example has to do before it goes.
    @ObservationIgnored var closes: (() -> Void)?
    @ObservationIgnored private var closing: Task<Void, Never>?

    /// How large it gets.
    static let growth = 1.7

    func show(_ new: Open) {
        closing?.cancel()
        // One finger is enough.
        guard open?.id != new.id || isClosing else { return }
        // On its way back, it turns around. An example has to begin anew.
        if open?.id == new.id, new.example == nil {
            isClosing = false
            return grow()
        }
        (open, isGrown, isClosing) = (new, false, false)
    }

    /// Once it is there, as small as the one it covers.
    func grow() { withAnimation(.spring(duration: 0.34, bounce: 0.18)) { isGrown = true } }

    /// A finger is gone. If it turned it, that was all, and the last amount can still be read for a moment. Else it stays until somebody taps beside
    /// it, and so it does while there is something to try.
    func letGo(hasTurned: Bool) {
        guard hasTurned, open?.example == nil else { return }
        closing?.cancel()
        closing = Task {
            guard (try? await Task.sleep(for: .seconds(0.7))) != nil, small?.isTurning != true, large?.isTurning != true else { return }
            close()
        }
    }

    func close() {
        guard let number = open?.number, !isClosing else { return }
        closing?.cancel()
        isClosing = true
        withAnimation(.spring(duration: 0.26, bounce: 0), completionCriteria: .logicallyComplete) { isGrown = false } completion: { [self] in
            // It may have grown again meanwhile, or be another one.
            if isClosing, open?.number == number { (open, isClosing) = (nil, false) }
        }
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

    func body(content: Content) -> some View {
        content
            .blur(radius: opener.isGrown ? 7 : 0)
            .opacity(opener.isGrown ? 0.4 : 1)
            .accessibilityHidden(opener.isGrown)
            .overlay {
                GeometryReader { page in
                    if let open = opener.open {
                        let frame = page.frame(in: .global)
                        // Above a keyboard that is on its way, and not only once it is there.
                        KnobPage(open: open, page: frame, height: min(frame.height, flight.top.map { $0 - frame.minY } ?? .infinity)).id(open.number)
                    }
                }
                .ignoresSafeArea(flight.isAway ? .keyboard : [], edges: .bottom)
            }
            .environment(opener)
            .onDisappear { opener.close() }
    }
}

private struct KnobPage: View {
    var open: KnobOpener.Open
    var page: CGRect
    /// What a keyboard leaves of it.
    var height: Double
    @Environment(KnobOpener.self) private var opener
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @ScaledMetric(relativeTo: .title2) private var textHeight = 58.0
    @State private var fieldHeight = 0.0

    var body: some View {
        let size = open.size * KnobOpener.growth
        let from = CGPoint(x: open.place.x - page.minX, y: open.place.y - page.minY)
        // Beside the field on an open phone that is turned, and under it elsewhere.
        let isWide = page.width > 700
        let top = open.example == nil || isWide ? 0 : fieldHeight + 24
        let isUnder = top + textHeight + size + 12 > height || (from.y - size / 2 - textHeight - 8 < top && from.y + size / 2 + textHeight + 8 < height)
        let middle = CGPoint(
            x: min(max(from.x, size / 2 + 6), page.width - size / 2 - 6),
            y: min(max(from.y, top + size / 2 + (isUnder ? 6 : textHeight + 8)), height - size / 2 - (isUnder ? textHeight + 8 : 6)))
        // Its view is larger than what is drawn.
        let inside = LargeKnob.room - 8
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(.rect)
                .ignoresSafeArea()
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in opener.close() })
                .accessibilityHidden(true)
            if let example = open.example {
                example
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { fieldHeight = $0 }
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 20)
                    .frame(width: isWide ? page.width * 0.54 : page.width)
                    .padding(.top, isWide ? max(middle.y - fieldHeight / 2, 8) : 12)
                    .opacity(opener.isGrown ? 1 : 0)
            }
            LargeKnob(face: open.face, turned: open.turned, opener: opener)
                .frame(width: size + 2 * LargeKnob.room, height: size + 2 * LargeKnob.room)
                .scaleEffect(opener.isGrown || reducesMotion ? 1 : 1 / KnobOpener.growth)
                .opacity(opener.isGrown || !reducesMotion ? 1 : 0)
                .overlay(alignment: isUnder ? .bottom : .top) {
                    text.alignmentGuide(.top) { $0[.bottom] - inside }.alignmentGuide(.bottom) { $0[.top] + inside }
                }
                .position(opener.isGrown || reducesMotion ? middle : from)
        }
        .animation(.spring(duration: 0.4, bounce: 0), value: height)
        .animation(.spring(duration: 0.4, bounce: 0), value: fieldHeight)
        .allowsHitTesting(opener.isGrown)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { opener.close() }
        .onAppear { opener.grow() }
        // Folded or turned, the page is another one. Lower it is only while the keyboard is open.
        .onChange(of: page.width) { opener.close() }
    }

    private var text: some View {
        VStack(spacing: 0) {
            Text(open.face.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(open.face.text).font(.title.weight(.semibold)).monospacedDigit()
        }
        .fixedSize()
        .opacity(opener.isGrown ? 1 : 0)
        .accessibilityHidden(true)
    }
}
