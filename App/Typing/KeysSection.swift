import KeyboardModel
import SwiftUI

/// The keys in two halves, which only an open phone has room for.
struct KeysSection: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.posture) private var posture
    /// The keyboard may have been turned on meanwhile.
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            Panel(title: "Split keyboard", columns: 3, isChanged: !model.settings.isUsual(.keys)) { withAnimation { model.settings.reset(.keys) } } content: {
                KeyChoices(values: KeyboardModel.Settings.Split.allCases, chosen: $model.settings.split) { $0.title }
                Knob(title: "Compact halves", value: $model.settings.compact, example: AnyView(RealKeyboard()))
                    .disabled(model.settings.split == .never || missing != nil)
                    .wholeRow()
            }
            if model.settings.split != .never, let missing { Note(missing) }
        }
    }

    /// How far the thumbs reach shows only on the keyboard itself, with the phone held as it is then.
    private var missing: LocalizedStringKey? {
        if phase == .active, !Setup.isOn { return "Turn on the keyboard to change this." }
        if model.settings.isSplit(posture) { return nil }
        return posture == .open ? "Turn the phone to landscape to change this." : "Open the phone to change this."
    }
}
