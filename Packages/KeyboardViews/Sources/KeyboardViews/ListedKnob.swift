import UIKit

/// A knob in a list that scrolls. There it only shows where it is: a finger that scrolled turned it, and one that meant to turn it scrolled.
/// A tap, a finger that rests on it, one that slides sideways, and one that draws a circle ask for the large one, which turns however one touches it.
public final class ListedKnob: UIView {
    public let knob: KnobView
    /// After a tap, or with the finger still down: then it turns the large one until it is lifted.
    public var opens: () -> Void {
        get { grip.opens }
        set { grip.opens = newValue }
    }
    /// The finger that opened it was lifted. - Parameter hasTurned: false where it only rested: then the large one is still to be turned.
    public var letGo: (_ hasTurned: Bool) -> Void {
        get { grip.letGo }
        set { grip.letGo = newValue }
    }
    /// The large one, once it is there.
    public var large: () -> KnobView? {
        get { grip.large }
        set { grip.large = newValue }
    }
    private let grip = KnobGrip()

    public init(stops: Int? = nil) {
        knob = KnobView(stops: stops)
        super.init(frame: .zero)
        // Only VoiceOver turns this one.
        knob.isUserInteractionEnabled = false
        addSubview(knob)
        addGestureRecognizer(grip)
    }

    public required init?(coder: NSCoder) { nil }

    public var isPale = false {
        didSet {
            grip.isEnabled = !isPale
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
    var letGo: (Bool) -> Void = { _ in }
    var large: () -> KnobView? = { nil }
    var stopsTheList = false
    static let rest = Duration.milliseconds(180)

    private var way = Way(from: .zero)
    private var finger: UITouch?
    private var resting: Task<Void, Never>?
    /// The large one has the finger.
    private var isPassedOn = false
    /// Where it was when that began.
    private var taken = CGPoint.zero, hasTurned = false

    /// What a finger on a small knob means, from the way it went.
    struct Way {
        enum Meaning { case unclear, list, knob }
        private(set) var meaning = Meaning.unclear
        private var began: CGPoint
        private var round: Round

        init(from point: CGPoint) { (began, round) = (point, Round(from: point)) }

        /// The list scrolls after about ten points. That it is a circle is clear only later, and then the list has to let go again.
        mutating func add(_ point: CGPoint) {
            guard meaning != .knob else { return }
            round.add(point)
            let (across, down) = (abs(point.x - began.x), abs(point.y - began.y))
            if hypot(across, down) > 8 { meaning = .list }
            if across > 16, across > 2.5 * down || round.circle != nil { meaning = .knob }
        }
    }

    var list: UIScrollView? { sequence(first: view?.superview, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first }

    /// The list has often begun to scroll before.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    private func take() {
        guard state == .possible, let finger else { return }
        resting?.cancel()
        (state, taken) = (.began, finger.location(in: nil))
        if let pan = list?.panGestureRecognizer, pan.state != .possible { (pan.isEnabled, pan.isEnabled) = (false, true) }
        opens()
    }

    /// The large one is made a moment after it was asked for.
    private func passOn(_ event: UIEvent) {
        guard let finger, let large = large() else { return }
        let at = finger.location(in: nil)
        if hypot(at.x - taken.x, at.y - taken.y) > 6 { hasTurned = true }
        if isPassedOn { large.touchesMoved([finger], with: event) } else { large.touchesBegan([finger], with: event) }
        isPassedOn = true
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        guard !stopsTheList else { return state = .failed }
        way = Way(from: touch.location(in: nil))
        resting = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.rest)) != nil, let self, way.meaning == .unclear else { return }
            take()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        guard state == .possible else { return passOn(event) }
        way.add(finger.location(in: nil))
        if way.meaning == .knob { take() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, event, isLifted: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, event, isLifted: false) }

    private func end(_ touches: Set<UITouch>, _ event: UIEvent, isLifted: Bool) {
        guard let finger, touches.contains(finger) else { return }
        guard state == .possible else {
            if isPassedOn { large()?.touchesEnded([finger], with: event) }
            state = isLifted ? .ended : .cancelled
            return letGo(hasTurned)
        }
        let isTap = isLifted && way.meaning == .unclear
        state = isTap ? .ended : .failed
        if isTap { opens() }
    }

    override func reset() {
        super.reset()
        resting?.cancel()
        (finger, resting, isPassedOn, hasTurned, stopsTheList) = (nil, nil, false, false, false)
    }
}
