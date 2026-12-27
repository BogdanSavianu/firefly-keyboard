import SwiftUI

/// iOS lets nobody but the person turn a keyboard on. This is where, and what it looks like there.
struct TurnOn: View {
    @Environment(Tour.self) private var tour
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var isOn = Setup.isOn
    /// It was turned on while this page was waiting.
    @State private var isNew = false

    var body: some View {
        TourPage(
            title: isOn ? "It’s on" : "Turn it on", hint: isOn ? nil : "iOS asks you to do this yourself, once.", next: isOn ? "Next" : "Later", isLater: !isOn, isLit: isOn
        ) {
            Plate(columns: 1) {
                if isOn {
                    Display {
                        Label { Text("Firefly is on.") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                    }
                } else {
                    SwitchPicture()
                    Steps(["Open the iPhone's Settings", "Tap Keyboards", "Turn on Firefly, and come back"])
                    KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if !isOn { Note("No Keyboards there? It is also under General, Keyboard, Keyboards.") }
            Note("Full Access is optional. It turns on haptics, dictation and the clipboard history.")
            Note("Nothing you type leaves your phone. What you dictate does only if you allow it.")
        }
        .onChange(of: phase) {
            let now = Setup.isOn
            if now, !isOn { isNew = true }
            withAnimation { isOn = now }
        }
        .sensoryFeedback(.success, trigger: isNew) { $1 }
        .task(id: isNew) {
            // Long enough to see that it worked.
            guard isNew, (try? await Task.sleep(for: .seconds(1.4))) != nil, tour.step == .turnOn else { return }
            tour.next()
        }
    }
}

/// The two switches as the iPhone's Settings show them. They turn on one after the other, over and over.
private struct SwitchPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var turned = 0
    @State private var isShown = true

    var body: some View {
        Display {
            VStack(spacing: 12) {
                row("Firefly", isOn: turned > 0)
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
                row("Allow Full Access", isOn: turned > 1, isOptional: true)
            }
            .opacity(isShown ? 1 : 0)
        }
        .accessibilityElement()
        .accessibilityLabel("In the iPhone's Settings there are two switches: Firefly, and Allow Full Access, which is optional.")
        .task { await turn() }
    }

    private func row(_ title: LocalizedStringKey, isOn: Bool, isOptional: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.subheadline.weight(isOptional ? .regular : .semibold)).foregroundStyle(.white.opacity(isOptional ? 0.7 : 1))
            if isOptional { Text("Optional").font(.footnote).foregroundStyle(.white.opacity(0.45)) }
            Spacer(minLength: 0)
            Toggle(isOn: .constant(isOn)) { EmptyView() }.labelsHidden().tint(.green).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func turn() async {
        do {
            while true {
                for count in 1...2 {
                    try await Task.sleep(for: .seconds(1.1))
                    withAnimation(reducesMotion ? .easeInOut(duration: 0.3) : .smooth(duration: 0.3)) { turned = count }
                }
                try await Task.sleep(for: .seconds(2.8))
                withAnimation(.easeIn(duration: 0.3)) { isShown = false }
                try await Task.sleep(for: .seconds(0.4))
                turned = 0
                withAnimation(.easeOut(duration: 0.3)) { isShown = true }
            }
        } catch {}
    }
}
