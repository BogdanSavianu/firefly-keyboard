import UIKit

/// A knob in a list that scrolls. It turns from the first move of a finger that means it, and the list doesn't move meanwhile. One that flicks up or
/// down over it scrolls the list. A larger one is shown over it while it is held, or after a tap.
public final class ListedKnob: UIView {
    public let knob: KnobView
    /// After a tap, or when a finger begins to turn it.
    public var opens: () -> Void {
        get { grip.opens }
        set { grip.opens = newValue }
    }
    /// It was touched while it is pale, and not to scroll.
    public var refused: () -> Void = {}
    private let grip: KnobGrip

    public init(stops: Int? = nil) {
        knob = KnobView(stops: stops)
        grip = KnobGrip(knob)
        super.init(frame: .zero)
        // The grip passes the finger on.
        knob.isUserInteractionEnabled = false
        addSubview(knob)
        addGestureRecognizer(grip)
        grip.refuses = { [weak self] in
            self?.knob.shake()
            self?.refused()
        }
    }

    public required init?(coder: NSCoder) { nil }

    public var isPale = false {
        didSet {
            grip.isPale = isPale
            guard knob.isPale != isPale else { return }
            knob.isPale = isPale
            knob.isUserInteractionEnabled = false
        }
    }

    /// A finger that stops the list means the list. That it glides is only known before the touch arrives.
    override public func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        grip.stopsTheList = grip.list?.isDecelerating ?? false
        return super.hitTest(point, with: event)
    }
}

final class KnobGrip: UIGestureRecognizer {
    var opens: () -> Void = {}
    var refuses: () -> Void = {}
    var stopsTheList = false
    var isPale = false
    static let rest = Duration.milliseconds(150)

    private unowned let knob: KnobView
    private var way = Way(from: .zero, at: 0)
    private var finger: UITouch?
    private var resting: Task<Void, Never>?
    private var step = Step.waits
    private enum Step { case waits, turns, isOver }

    init(_ knob: KnobView) {
        self.knob = knob
        super.init(target: nil, action: nil)
    }

    /// What a finger on a small knob means, from the way it goes and how fast.
    struct Way {
        enum Meaning { case unclear, list, knob }
        private(set) var meaning = Meaning.unclear
        /// All of it: the knob makes up for what it did before that was clear.
        private(set) var points: [CGPoint]
        private var times: [TimeInterval]

        /// Slower than this a finger turns, and faster it scrolls, in points a second.
        static let flick = 320.0

        init(from point: CGPoint, at time: TimeInterval) { (points, times) = ([point], [time]) }

        mutating func add(_ point: CGPoint, at time: TimeInterval) {
            guard meaning == .unclear else { return }
            points.append(point)
            times.append(time)
            let (across, down) = (abs(point.x - points[0].x), abs(point.y - points[0].y))
            let far = hypot(across, down)
            guard far > 8 else { return }
            // The list only goes up and down. A thumb that scrolls it leans, but never as far as this.
            guard down > across else { return meaning = .knob }
            let first = times.firstIndex { time - $0 < 0.06 } ?? 0
            let from = min(first, points.count - 2)
            let speed = hypot(point.x - points[from].x, point.y - points[from].y) / max(time - times[from], 0.001)
            // One that scrolls may only be getting faster.
            if speed > Self.flick { meaning = .list } else if far > 14 { meaning = .knob }
        }
    }

    var list: UIScrollView? { sequence(first: view?.superview, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first }

    /// The list waits until it is clear that the finger means it, and so does a sheet that could be pulled down.
    override func shouldBeRequiredToFail(by other: UIGestureRecognizer) -> Bool {
        guard other is UIPanGestureRecognizer, let around = other.view, let view else { return false }
        return view.isDescendant(of: around)
    }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    private func take() {
        guard step == .waits, finger != nil else { return }
        resting?.cancel()
        (state, step) = (.began, isPale ? .isOver : .turns)
        guard !isPale else { return refuses() }
        opens()
        knob.begin(at: way.points[0])
        for point in way.points.dropFirst() { knob.go(to: point) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        guard !stopsTheList else { return fail() }
        way = Way(from: touch.location(in: nil), at: touch.timestamp)
        resting = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.rest)) != nil, let self, way.meaning == .unclear else { return }
            take()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        // While the app was busy, iOS puts several moves into one.
        let moves = event.coalescedTouches(for: finger) ?? []
        for move in moves.isEmpty ? [finger] : moves { go(to: move.location(in: nil), at: move.timestamp) }
    }

    private func go(to point: CGPoint, at time: TimeInterval) {
        switch step {
        case .isOver: break
        case .turns: knob.go(to: point)
        case .waits:
            way.add(point, at: time)
            switch way.meaning {
            case .unclear: break
            case .list: fail()
            case .knob: take()
            }
        }
    }

    private func fail() {
        resting?.cancel()
        (state, step) = (.failed, .isOver)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, isLifted: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, isLifted: false) }

    private func end(_ touches: Set<UITouch>, isLifted: Bool) {
        guard let finger, touches.contains(finger) else { return }
        guard step == .waits else {
            if step == .turns { knob.end(isTap: false) }
            step = .isOver
            // One that failed is over already.
            if state != .failed { state = isLifted ? .ended : .cancelled }
            return
        }
        resting?.cancel()
        (state, step) = (isLifted ? .ended : .failed, .isOver)
        if isLifted { isPale ? refuses() : opens() }
    }

    override func reset() {
        super.reset()
        resting?.cancel()
        (finger, resting, stopsTheList, step) = (nil, nil, false, .waits)
    }
}
