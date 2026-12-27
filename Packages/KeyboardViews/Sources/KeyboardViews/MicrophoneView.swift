import KeyboardModel
import UIKit

/// A small microphone beside the suggestions. A tap on it, and one speaks instead of typing. It never moves by itself.
final class MicrophoneView: UIView {
    var tapped: () -> Void = {}
    /// A finger landed on it.
    var pressed: () -> Void = {}
    /// How much of its lower edge belongs to the keys under it.
    var edge = 0.0
    private let cover = CALayer(), picture = CALayer()
    private var which: Style.Microphone?
    /// In points, as it was drawn.
    private static let size = CGSize(width: 46, height: 44)
    /// How large it is beside that, in a bar as high as they usually are.
    private static let share = 0.93
    private var touch: UITouch?

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        for part in [cover, picture] { layer.addSublayer(part) }
        picture.minificationFilter = .trilinear
        accessibilityTraits = .button
        accessibilityLabel = String(localized: "Dictation")
        accessibilityIdentifier = "microphone"
    }

    required init?(coder: NSCoder) { nil }

    static func picture(_ which: Style.Microphone) -> UIImage? {
        Bundle.module.path(forResource: "Microphones/\(which.rawValue)", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
    }

    /// - Parameters middle: seen from this view; share: beside the usual size; closes: a piece of the case that hides the holes around it.
    func show(_ which: Style.Microphone, middle: CGPoint, share: Double, closes: CGImage?) {
        cover.contents = closes
        let size = closes.map { CGSize(width: $0.width / 2, height: $0.height / 2) } ?? .zero
        cover.frame = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        picture.bounds.size = CGSize(width: Self.size.width * Self.share * share, height: Self.size.height * Self.share * share)
        picture.position = middle
        guard which != self.which else { return }
        self.which = which
        picture.contents = Self.picture(which)?.cgImage
    }

    /// Nothing is dictated in this field.
    var isPale = false {
        didSet {
            picture.opacity = isPale ? 0.35 : 1
            accessibilityTraits = isPale ? [.button, .notEnabled] : .button
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.contains(point) && point.y < bounds.height - edge }

    private func press(_ isDown: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(isDown ? 0.06 : 0.22)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        picture.transform = isDown ? CATransform3DTranslate(CATransform3DMakeScale(0.94, 0.94, 1), 0, 1, 0) : CATransform3DIdentity
        CATransaction.commit()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touch == nil, !isPale else { return }
        touch = touches.first
        press(true)
        pressed()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        letGo()
        if bounds.insetBy(dx: -14, dy: -14).contains(touch.location(in: self)) { tapped() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { letGo() }

    func letGo() {
        touch = nil
        press(false)
    }

    override func accessibilityActivate() -> Bool {
        guard !isPale else { return false }
        tapped()
        return true
    }
}
