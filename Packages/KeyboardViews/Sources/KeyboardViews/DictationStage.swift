import KeyboardModel
import UIKit

/// While somebody speaks and the words are written: the keys out of focus, the blocks that follow the voice, and a cross to stop it all.
/// It takes every touch: one on the cross cancels, any other says that all was said.
final class DictationStage: UIView {
    struct Place: Equatable {
        /// What goes out of focus, and what in it doesn't.
        var plate: CGRect, radius: Double
        var sharp: [CGRect] = [], sharpRadius = 0.0
        /// The middle of the blocks, how large they are beside the usual ones, and where they are.
        var blocks: CGPoint, share: Double, isInKey: Bool
        /// The middle of the cross, and where a finger means it.
        var cross: CGPoint, area: CGRect
        var colors: [Tint], ink: Tint, ground: Tint, veil: Tint
        /// Of what is written on the ground.
        var letters: Tint
        var isDark: Bool
        /// Closes the holes behind them.
        var cover: SuggestionBar.Cover?
    }

    var finish: () -> Void = {}
    var cancel: () -> Void = {}
    var stage = Dictation.Stage.off {
        didSet {
            blocks.stage = stage
            if stage != oldValue { say() }
        }
    }
    private let haze = Haze(0.15)
    private let veil = CAShapeLayer()
    private let front = UIView()
    private let cross = UIView()
    private let ground = CALayer(), lines = CAShapeLayer()
    private let covers = [CALayer(), CALayer()]
    /// Why nothing was written yet, in place of the blocks. Without a bar it is over the letters.
    private let words = UILabel()
    private var isTold = false
    private(set) var blocks = BlocksView(.bar)
    private(set) var place: Place?
    private(set) var isGoing = false
    /// It should be seen, and is as soon as it has its place.
    private var isWanted = false, isSeen = false
    /// A finger ended it, and not a silence.
    private var isDone = false
    private var touch: (touch: UITouch, isOnCross: Bool)?

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        accessibilityViewIsModal = true
        veil.fillRule = .evenOdd
        addSubview(haze)
        layer.addSublayer(veil)
        for view in [front, blocks, cross] { addSubview(view) }
        for cover in covers {
            // Only its middle gets wider.
            cover.contentsCenter = CGRect(x: 0.49, y: 0, width: 0.02, height: 1)
            front.layer.addSublayer(cover)
        }
        for view in [front, cross] { view.isUserInteractionEnabled = false }
        cross.bounds.size = CGSize(width: 28, height: 28)
        ground.frame = cross.bounds
        ground.cornerRadius = 14
        let path = UIBezierPath()
        for (from, to) in [(CGPoint(x: 9.4, y: 9.4), CGPoint(x: 18.6, y: 18.6)), (CGPoint(x: 18.6, y: 9.4), CGPoint(x: 9.4, y: 18.6))] {
            path.move(to: from)
            path.addLine(to: to)
        }
        (lines.path, lines.lineWidth, lines.lineCap, lines.fillColor) = (path.cgPath, 1.9, .round, nil)
        for part in [ground, lines] { cross.layer.addSublayer(part) }
        (words.numberOfLines, words.textAlignment, words.isUserInteractionEnabled) = (0, .center, false)
        (words.layer.cornerCurve, words.clipsToBounds) = (.continuous, true)
        addSubview(words)
        for view in [front, blocks, cross, words] { view.alpha = 0 }
        veil.opacity = 0
    }

    /// What was said is still there, and a tap tries again.
    private func say() {
        var text: String?
        if case .waiting(let problem) = stage { text = problem.title + "\n" + String(localized: "Tap to try again") }
        if let text {
            words.text = text
            isTold = true
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
            UIAccessibility.post(notification: .announcement, argument: text)
        } else if isTold { isTold = false } else { return }
        guard let place, !isGoing else { return }
        spread(place)
        UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { [self] in
            words.alpha = isTold ? 1 : 0
            blocks.alpha = isTold && !place.isInKey ? 0 : 1
        }
    }

    private func spread(_ place: Place) {
        let isOnKeys = place.isInKey || place.plate.contains(place.blocks)
        words.font = .systemFont(ofSize: isOnKeys ? 15 : 13, weight: .medium)
        (words.textColor, words.backgroundColor) = (UIColor(cgColor: place.letters.cg), isOnKeys ? UIColor(cgColor: place.ground.cg) : .clear)
        words.layer.cornerRadius = isOnKeys ? 14 : 0
        let room = words.sizeThatFits(CGSize(width: place.plate.width - 80, height: place.plate.height))
        words.bounds.size = isOnKeys ? CGSize(width: ceil(room.width) + 32, height: ceil(room.height) + 20) : CGSize(width: ceil(room.width), height: ceil(room.height))
        words.center = isOnKeys ? CGPoint(x: place.plate.midX, y: place.plate.midY) : place.blocks
        let middle = isTold && !isOnKeys ? words.bounds.width : blocks.size.whole.width * place.share
        for (cover, (at, width)) in zip(covers, [(place.blocks.x, middle), (place.cross.x, 0)]) {
            cover.isHidden = place.cover == nil || place.isInKey
            guard let made = place.cover else { continue }
            cover.contents = made.picture
            cover.frame = CGRect(x: 0, y: 0, width: max(width + 2 * made.beside, made.size.width), height: made.size.height)
            cover.position.x = at
        }
    }

    required init?(coder: NSCoder) { nil }

    func lay(_ place: Place) {
        guard place != self.place || haze.frame != bounds else { return }
        self.place = place
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if place.isInKey != (blocks.size == .key) {
            let new = BlocksView(place.isInKey ? .key : .bar)
            (new.stage, new.isExample, new.alpha) = (blocks.stage, blocks.isExample, blocks.alpha)
            insertSubview(new, aboveSubview: blocks)
            blocks.stop()
            blocks.removeFromSuperview()
            blocks = new
            if isSeen { new.run() }
        }
        haze.frame = bounds
        let path = UIBezierPath(roundedRect: place.plate, cornerRadius: place.radius)
        for key in place.sharp { path.append(UIBezierPath(roundedRect: key, cornerRadius: place.sharpRadius)) }
        haze.shape = Hole(frame: bounds, path: path.cgPath)
        (veil.frame, veil.path, veil.fillColor) = (bounds, path.cgPath, place.veil.cg)
        front.frame = bounds
        blocks.transform = .identity
        blocks.center = place.blocks
        blocks.transform = CGAffineTransform(scaleX: place.share, y: place.share)
        blocks.color(place.colors)
        cross.center = place.cross
        lines.strokeColor = place.ink.cg
        ground.backgroundColor = place.ground.cg
        ground.isHidden = place.isInKey
        spread(place)
        if isSeen, !isGoing { blocks.alpha = isTold && !place.isInKey ? 0 : 1 }
        CATransaction.commit()
        if isWanted { come() }
    }

    /// A mask that a blur accepts has to be a view.
    private final class Hole: UIView {
        override class var layerClass: AnyClass { CAShapeLayer.self }
        init(frame: CGRect, path: CGPath) {
            super.init(frame: frame)
            let shape = self.layer as! CAShapeLayer
            (shape.path, shape.fillRule) = (path, .evenOdd)
        }
        required init?(coder: NSCoder) { nil }
    }

    func come() {
        isWanted = true
        guard let place, !isSeen else { return }
        isSeen = true
        let isBlurred = !UIAccessibility.isReduceTransparencyEnabled
        if isBlurred { haze.come(isDark: place.isDark) }
        fade(veil, to: isBlurred ? 0.38 : 0.7, in: 0.2)
        blocks.run()
        // The words go before these come.
        UIView.animate(withDuration: 0.16, delay: 0.09, options: [.curveEaseOut, .allowUserInteraction]) { [self] in
            for view in [front, blocks, cross] { view.alpha = 1 }
        }
    }

    func go(then done: @escaping () -> Void) {
        (isGoing, isWanted) = (true, false)
        // The keys are touched again: at once if a finger ended it. It also ends by itself, and a tap that comes a little later was meant to do that,
        // not to press what is under it, as return.
        let waits = !isDone && isUserInteractionEnabled
        isUserInteractionEnabled = waits
        haze.go()
        fade(veil, to: 0, in: 0.2)
        UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseIn, .beginFromCurrentState, .allowUserInteraction]) { [self] in
            for view in [front, blocks, cross, words] { view.alpha = 0 }
        }
        Task { [weak self] in
            // As long as the keys need to come back into focus.
            try? await Task.sleep(for: .milliseconds(240))
            self?.blocks.stop()
            if waits { try? await Task.sleep(for: .milliseconds(110)) }
            done()
        }
    }

    private func fade(_ layer: CALayer, to opacity: Float, in seconds: Double) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        layer.opacity = opacity
        CATransaction.commit()
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isGoing, touch == nil, let new = touches.first, let place else { return }
        touch = (new, place.area.contains(new.location(in: self)))
        if touch?.isOnCross == true { press(true) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch.touch), let place else { return }
        let isOn = place.area.insetBy(dx: -12, dy: -12).contains(touch.touch.location(in: self))
        letGo()
        guard !isGoing else { return }
        if !touch.isOnCross { end(finish) } else if isOn { end(cancel) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch, touches.contains(touch.touch) { letGo() }
    }

    private func end(_ how: () -> Void) {
        isDone = true
        how()
    }

    private func letGo() {
        touch = nil
        press(false)
    }

    private func press(_ isDown: Bool) {
        UIView.animate(withDuration: isDown ? 0.06 : 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { [cross] in
            cross.transform = isDown ? CGAffineTransform(scaleX: 0.86, y: 0.86) : .identity
        }
    }

    // MARK: VoiceOver

    private final class Button: UIAccessibilityElement {
        var act: () -> Void = {}
        override func accessibilityActivate() -> Bool {
            act()
            return true
        }
    }

    override var accessibilityElements: [Any]? {
        get {
            guard !isGoing, let place else { return [] }
            func button(_ name: String, _ frame: CGRect, _ act: @escaping () -> Void) -> Button {
                let button = Button(accessibilityContainer: self)
                (button.accessibilityLabel, button.accessibilityTraits, button.accessibilityFrameInContainerSpace, button.act) = (name, .button, frame, act)
                return button
            }
            var main: String? = stage.isSpeaking ? String(localized: "Finish dictation") : nil
            if case .waiting = stage { main = String(localized: "Try again") }
            return (main.map { [button($0, place.plate) { [weak self] in self.map { $0.end($0.finish) } }] } ?? [])
                + [button(String(localized: "Cancel dictation"), place.area) { [weak self] in self.map { $0.end($0.cancel) } }]
        }
        set {}
    }

    override func accessibilityPerformEscape() -> Bool {
        end(cancel)
        return true
    }
}
