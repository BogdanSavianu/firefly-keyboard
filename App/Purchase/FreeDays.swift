import KeyboardModel
import SwiftUI

extension View {
    /// Says once that the first days are over. The keyboard has changed by then, and nobody would know why.
    func tellsWhenFreeDaysEnd() -> some View { modifier(FreeDays()) }
}

struct FreeDays: ViewModifier {
    static let toldKey = "toldFreeDaysEnded"
    @AppStorage(toldKey) private var isTold = false
    @Environment(SettingsModel.self) private var model
    @Environment(\.unlock) private var unlock
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onChange(of: phase, initial: true) { tell() }
            .onChange(of: model.settings.pass) { tell() }
    }

    private func tell() {
        let pass = model.settings.pass
        guard phase == .active, !isTold, pass.freeUntil != nil, !pass.includes(.looks) else { return }
        isTold = true
        unlock(.ended)
    }
}
