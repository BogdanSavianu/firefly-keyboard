import SwiftUI

extension EnvironmentValues {
    /// Whether this phone folds. What only an open phone can do isn't shown on another.
    @Entry var folds = false
}

extension View {
    func knowsWhetherItFolds() -> some View { modifier(Folding()) }
}

/// A phone that folds is one with a hinge. iOS tells a moment after the start, so the answer is kept for the next one.
private struct Folding: ViewModifier {
    @AppStorage("folds") private var folds = false

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.environment(\.folds, folds).onHingeChange { folds = $1.hinge != nil }
        } else {
            content
        }
    }
}
