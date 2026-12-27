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
        var isDark: Bool
        /// Closes the holes behind them.
        var cover: SuggestionBar.Cover?
    }

    var finish: () -> Void = {}
    var cancel: () -> Void = {}
    private let haze = Haze(0.15)
    private let veil = CAShapeLayer()
    private let front = UIView()
    private let cross = UIView()
    private let ground = CALayer(), lines = CAShapeLayer()
    private let covers = [CALayer(), CALayer()]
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
        for view in [front, blocks, cross] { view.alpha = 0 }
        veil.opacity = 0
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
        for (cover, (middle, width)) in zip(covers, [(place.blocks.x, blocks.size.whole.width * place.share), (place.cross.x, 0)]) {
            cover.isHidden = place.cover == nil || place.isInKey
            guard let made = place.cover else { continue }
            cover.contents = made.picture
            cover.frame = CGRect(x: 0, y: 0, width: max(width + 2 * made.beside, made.size.width), height: made.size.height)
            cover.position.x = middle
        }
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
            for view in [front, blocks, cross] { view.alpha = 0 }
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
            let isSpeaking = blocks.stage.isSpeaking
            return (isSpeaking ? [button(String(localized: "Finish dictation"), place.plate) { [weak self] in self.map { $0.end($0.finish) } }] : [])
                + [button(String(localized: "Cancel dictation"), place.area) { [weak self] in self.map { $0.end($0.cancel) } }]
        }
        set {}
    }

    override func accessibilityPerformEscape() -> Bool {
        end(cancel)
        return true
    }
}
