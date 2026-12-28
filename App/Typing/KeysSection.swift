import KeyboardModel
import SwiftUI

/// The keys in two halves, which only an open phone has room for.
struct KeysSection: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.posture) private var posture
    /// The keyboard may have been turned on meanwhile.
    @Environment(\.scenePhase) private var phase
    /// How often the pale knob was touched.
    @State private var touched = 0

    var body: some View {
        @Bindable var model = model
        Panel(title: "Split keyboard", columns: 3, isChanged: !model.settings.isUsual(.keys)) { withAnimation { model.settings.reset(.keys) } } content: {
            KeyChoices(values: KeyboardModel.Settings.Split.allCases, chosen: $model.settings.split) { $0.title }
            Knob(title: "Compact halves", value: $model.settings.compact, example: AnyView(RealKeyboard()), missing: missing) { withAnimation { touched += 1 } }
                .wholeRow()
            // Never is a choice, and nothing to be told about before one touches the knob.
            if let missing, touched > 0 || model.settings.split != .never { MissingDisplay(missing: missing, touched: touched).wholeRow() }
        }
        .onChange(of: missing) { touched = 0 }
    }

    /// How far the thumbs reach shows only on the keyboard itself, with the phone held as it is then.
    private var missing: Missing? {
        if model.settings.split == .never { return Missing(text: "Split the keyboard to change this.", symbol: .of("rectangle.split.2x1")) }
        if phase == .active, !Setup.isOn { return Missing(text: "Turn on the keyboard to change this.", symbol: .of("keyboard")) }
        if model.settings.isSplit(posture) { return nil }
        return posture == .open
            ? Missing(text: "Turn the phone to landscape to change this.", symbol: .of("rectangle.landscape.rotate")) : Missing(text: "Open the phone to change this.", symbol: .opening)
    }
}
