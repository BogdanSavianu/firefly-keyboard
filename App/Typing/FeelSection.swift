import KeyboardModel
import KeyboardViews
import SwiftUI

/// What a key sounds and feels like.
struct FeelSection: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var haptics = KeyHaptics()
    @State private var felt: KeyboardModel.Settings.Feel?
    /// The keyboard can write into our folder only with Full Access, and does so when it opens.
    @State private var hasFullAccess = true
    /// How often the pale knob was touched.
    @State private var touched = 0

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            Panel(title: "Sound and haptics", columns: 1, isChanged: !model.settings.isUsual(.feel)) { withAnimation { model.settings.reset(.feel) } } content: {
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
                layout {
                    KnobChoice(title: "Haptics", values: KeyboardModel.Settings.Feel.allCases, chosen: $model.settings.feel) { $0.title }
                    Text(model.settings.feel.title)
                        .font(.headline)
                        .contentTransition(.opacity)
                        .animation(.smooth(duration: 0.15), value: model.settings.feel)
                        .frame(maxWidth: .infinity, alignment: size.isAccessibilitySize ? .center : .leading)
                        // The knob says it.
                        .accessibilityHidden(true)
                    Knob(title: "Strength", value: $model.settings.feelStrength, range: 0.1...1, clicks: false, missing: missing) { withAnimation { touched += 1 } }
                        .onChange(of: Int(model.settings.feelStrength * 25)) { haptics.knock(model.settings) }
                        .frame(maxWidth: size.isAccessibilitySize ? .infinity : 110)
                }
                if let missing, touched > 0 { MissingDisplay(missing: missing, touched: touched) }
                KeySwitch(title: "Key clicks", symbol: "speaker.wave.2", isOn: $model.settings.sound, share: 0.95, isLow: true)
                if needsAccess {
                    KeyButton(title: "Allow Full Access", symbol: "lock.open") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if needsAccess { Note("Without it, the keyboard can’t play haptics.") }
        }
        .task(id: model.settings.feel, play)
        .onChange(of: missing) { touched = 0 }
        .onChange(of: phase, initial: true) { hasFullAccess = Kept.health.written != nil }
    }

    private var missing: Missing? { model.settings.feel == .off ? Missing(text: "Turn on haptics to change this.", symbol: .of("iphone.radiowaves.left.and.right")) : nil }
    private var needsAccess: Bool { model.settings.feel != .off && !hasFullAccess }

    /// Not when the screen opens, and once a knob rests.
    private func play() async {
        let feel = model.settings.feel
        guard let before = felt else { return felt = feel }
        guard before != feel, (try? await Task.sleep(for: .seconds(0.15))) != nil else { return }
        felt = feel
        haptics.sample(model.settings)
    }
}
