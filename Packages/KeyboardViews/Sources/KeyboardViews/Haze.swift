import UIKit

/// What lies under it goes out of focus. iOS only has blurs that leave nothing to see. One that stops on its way there leaves the keys.
final class Haze: UIView {
    private let blur = UIVisualEffectView()
    private var focus: UIViewPropertyAnimator?
    /// How far it goes, of all the blur there is. Also how long that takes.
    private let strength: Double

    init(_ strength: Double) {
        self.strength = strength
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        addSubview(blur)
    }

    required init?(coder: NSCoder) { nil }

    /// Only this much of it is there.
    var shape: UIView? {
        get { blur.mask }
        set { blur.mask = newValue }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
    }

    func come(isDark: Bool) {
        focus?.stopAnimation(true)
        UIView.performWithoutAnimation { blur.effect = nil }
        let focus = UIViewPropertyAnimator(duration: 1, curve: .linear) { [blur] in
            blur.effect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
        }
        focus.startAnimation()
        self.focus = focus
        Task { [weak focus, strength] in
            try? await Task.sleep(for: .seconds(strength))
            if let focus, focus.state == .active, !focus.isReversed { focus.pauseAnimation() }
        }
    }

    func go() {
        guard let focus, focus.state == .active else { return }
        focus.pauseAnimation()
        focus.isReversed = true
        focus.startAnimation()
    }

    /// Before it goes: an animator that waits in the middle must not be let go.
    override func willMove(toSuperview view: UIView?) {
        super.willMove(toSuperview: view)
        guard view == nil, let focus, focus.state == .active else { return }
        focus.stopAnimation(true)
        self.focus = nil
    }
}
