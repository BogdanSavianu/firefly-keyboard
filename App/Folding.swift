import KeyboardModel
import SwiftUI

extension EnvironmentValues {
    /// Whether this phone folds. What only an open phone can do isn't shown on another.
    @Entry var folds = false
    /// How it is held now, read from the window.
    @Entry var posture = Posture.folded
}

extension View {
    /// Tells everything inside about the phone. For the whole window.
    func knowsThePhone() -> some View { modifier(Phone()) }
}

private struct Phone: ViewModifier {
    /// A phone that folds is one with a hinge.
    @AppStorage("folds") private var folds = false
    @State private var width = 0.0
    @Environment(\.verticalSizeClass) private var height

    func body(content: Content) -> some View {
        let known = content
            .environment(\.folds, folds)
            .environment(\.posture, Posture(width: width, isShort: height == .compact))
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        if #available(iOS 27.1, *) { known.onHingeChange { folds = $1.hinge != nil } } else { known }
    }
}
