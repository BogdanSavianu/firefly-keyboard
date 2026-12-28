import KeyboardModel
import KeyboardViews
import SwiftUI

/// An amount, on a knob of metal with lights around it.
struct Knob: View {
    var title: LocalizedStringResource
    @Binding var value: Double
    var range = 0.0...1.0
    /// Where the page itself lets one feel it.
    var clicks = true
    /// What it changes, to see and try while it is held.
    var example: AnyView?
    /// Why it can't be turned now. It is pale then, and says so when it is touched.
    var missing: Missing?
    /// It was touched all the same.
    var refused: () -> Void = {}

    var body: some View {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        let text = (value / range.upperBound).formatted(.percent.precision(.fractionLength(0)))
        VStack(spacing: 2) {
            SmallKnob(face: .init(title: String(localized: title), level: share, text: text), size: 92, example: example, missing: missing, refused: refused) {
                value = range.lowerBound + $0 * (range.upperBound - range.lowerBound)
            }
            VStack(spacing: 0) {
                Text(title).font(.footnote.weight(.semibold))
                Text(text).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            .opacity(missing == nil ? 1 : 0.5)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: clicks ? Int(share * 12) : 0)
    }
}

/// A knob that clicks from one thing to the next.
struct KnobChoice<Value: Hashable>: View {
    var title: LocalizedStringResource
    var values: [Value]
    @Binding var chosen: Value
    var name: (Value) -> String

    var body: some View {
        let last = Double(max(values.count - 1, 1))
        SmallKnob(face: .init(title: String(localized: title), level: Double(values.firstIndex(of: chosen) ?? 0) / last, stops: values.count, text: name(chosen)), size: 104) {
            let new = values[Int(($0 * last).rounded())]
            if new != chosen { chosen = new }
        }
    }
}

/// What a knob shows, small or large.
struct KnobFace: Equatable {
    var title: String
    /// 0 to 1.
    var level: Double
    var stops: Int?
    var text: String
}

/// In the page. While a finger turns it, or after a tap, a larger one is over it.
private struct SmallKnob: View {
    var face: KnobFace
    var size: Double
    var example: AnyView?
    var missing: Missing?
    var refused: () -> Void = {}
    var turned: (Double) -> Void
    @State private var id = UUID()
    @State private var refusals = 0
    @Environment(KnobOpener.self) private var opener

    var body: some View {
        KnobInTheList(face: face, size: size, missing: missing, turned: turned, opener: opener) { place in
            opener.show(.init(id: id, face: face, size: size, place: place, example: example, turned: turned))
        } refused: {
            refusals += 1
            refused()
            if let missing { AccessibilityNotification.Announcement(String(localized: missing.text)).post() }
        }
        .frame(width: size, height: size)
        // The large one grows out of it, and is over it until it is as small again.
        .opacity(opener.isGrown && opener.open?.id == id ? 0 : 1)
        .animation(nil, value: opener.isGrown)
        .onChange(of: face) { if opener.open?.id == id { opener.open?.face = face } }
        .sensoryFeedback(.warning, trigger: refusals)
    }
}

private struct KnobInTheList: UIViewRepresentable {
    var face: KnobFace
    var size: Double
    var missing: Missing?
    var turned: (Double) -> Void
    var opener: KnobOpener
    var opens: (CGPoint) -> Void
    var refused: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glow) private var glow
    @Environment(\.displayScale) private var scale

    func makeUIView(context: Context) -> KnobHolder<ListedKnob> {
        let listed = ListedKnob(stops: face.stops)
        return KnobHolder(listed, knob: listed.knob, grown: size * KnobOpener.growth)
    }

    func updateUIView(_ view: KnobHolder<ListedKnob>, context: Context) {
        view.wear(face, turned, LightSettings(like: glow), scheme, scale)
        view.content.isPale = missing != nil || !context.environment.isEnabled
        view.content.knob.accessibilityHint = missing.map { String(localized: $0.text) }
        view.content.knob.freed = { [weak opener] in opener?.letGo(hasTurned: $0) }
        view.content.refused = refused
        view.content.opens = { [weak view, opens, opener] in
            guard let view else { return }
            opener.small = view.content.knob
            opens(view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
        }
    }
}

/// The one that is seen while it turns. After a tap it is the one to turn.
struct LargeKnob: UIViewRepresentable {
    var face: KnobFace
    var turned: (Double) -> Void
    var opener: KnobOpener
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glow) private var glow
    @Environment(\.displayScale) private var scale
    /// Around it, where a finger is still for it.
    static let room = 24.0

    func makeUIView(context: Context) -> KnobHolder<KnobView> {
        let knob = KnobView(stops: face.stops)
        opener.large = knob
        return KnobHolder(knob, knob: knob, room: Self.room)
    }

    func updateUIView(_ view: KnobHolder<KnobView>, context: Context) {
        view.wear(face, turned, LightSettings(like: glow), scheme, scale)
        view.content.freed = { [weak opener] in opener?.letGo(hasTurned: $0) }
    }
}

/// Draws a knob as large as its view.
final class KnobHolder<Content: UIView>: UIView {
    let content: Content
    private let knob: KnobView
    private let room: Double, grown: Double?
    private var surface: (plate: Tint, light: LightSettings, scale: Double)? { didSet { setNeedsLayout() } }

    init(_ content: Content, knob: KnobView, room: Double = 0, grown: Double? = nil) {
        (self.content, self.knob, self.room, self.grown) = (content, knob, room, grown)
        super.init(frame: .zero)
        addSubview(content)
    }

    required init?(coder: NSCoder) { nil }

    func wear(_ face: KnobFace, _ turned: @escaping (Double) -> Void, _ light: LightSettings, _ scheme: ColorScheme, _ scale: Double) {
        knob.turned = { level, _ in turned(level) }
        knob.spoken = { face.text }
        knob.accessibilityLabel = face.title
        surface = (scheme.plastic.plate, light, scale)
        // A finger on it knows better.
        if !knob.isTurning, abs(knob.level - face.level) > 0.0005 { knob.turn(to: face.level) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        (content.frame, knob.frame) = (bounds, bounds)
        if let surface, bounds.width > 0 { knob.show(on: surface.plate, light: surface.light, scale: surface.scale, room: room, grown: grown) }
    }
}

extension LightSettings {
    /// Only its colors: with its strength and speed in it, a knob that turns those was drawn again at every step.
    fileprivate init(like other: LightSettings) {
        self.init()
        (palette, color) = (other.palette, other.color)
    }
}
