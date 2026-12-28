import KeyboardModel
import SwiftUI

/// Something locked that somebody just wanted.
struct Wish: Identifiable {
    enum What {
        /// All of them, from the settings.
        case looks
        case look(Style)
        /// Already on its key, to see it there.
        case artisan(on: Style)
        case ownLook
        case cloud
        /// The first days are over.
        case ended
    }

    let id = UUID()
    var what: What
    /// It comes true when it was bought.
    var then: () -> Void
}

struct UnlockAction {
    fileprivate var ask: (Wish) -> Void = { _ in }

    func callAsFunction(_ what: Wish.What, then: @escaping () -> Void = {}) { ask(Wish(what: what, then: then)) }
}

extension EnvironmentValues {
    @Entry var unlock = UnlockAction()
}

extension View {
    /// For the window, and for each page that covers it: what is locked in there can be asked for.
    func unlocks() -> some View { modifier(Unlocks()) }
}

private struct Unlocks: ViewModifier {
    @State private var wish: Wish?
    @State private var granted: Wish?

    func body(content: Content) -> some View {
        content
            .environment(\.unlock, UnlockAction { wish = $0 })
            .sheet(item: $wish) {
                // Once the page is gone: some wishes go on with a question of their own.
                granted?.then()
                granted = nil
            } content: { wish in
                UnlockView(what: wish.what) { granted = wish }
            }
    }
}
