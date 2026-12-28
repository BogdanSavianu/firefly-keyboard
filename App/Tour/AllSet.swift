import KeyboardModel
import SwiftUI

/// The end of it: what else there is, for whoever wants to look.
struct AllSet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.scenePhase) private var phase
    @State private var isOn = Setup.isOn
    @State private var customized: Style?

    var body: some View {
        TourPage(
            title: isOn ? "That’s all you need" : "Almost there",
            hint: isOn ? "The rest is here when you want it." : "Firefly still has to be turned on. The rest is here when you want it.",
            next: isOn ? "Start typing" : "Later", isLater: !isOn, isLit: true
        ) {
            Plate {
                if !isOn { KeyButton(title: "Turn it on", symbol: "power") { tour.go(to: .turnOn) }.wholeRow() }
                KeyLink(title: "Dictation", symbol: "mic") { DictationView() }
                KeyLink(title: "Stickers", symbol: "face.smiling") { StickersView() }
                KeyLink(title: "Shortcuts", symbol: "text.insert") { ShortcutsView() }
                KeyLink(title: "Clipboard history", symbol: "clipboard") { ClipboardView() }
                KeyLink(title: "Hotkeys", symbol: "command") { HotkeysView() }
                if worn.takesArtisans {
                    Button { customized = worn } label: { KeyFace(title: Text("Artisan keys"), symbol: "cube", corner: .leads(nil)) }.buttonStyle(KeyStyle())
                }
            }
        }
        .onChange(of: phase) { isOn = Setup.isOn }
        .fullScreenCover(item: $customized) { CustomizeView(style: $0, in: model.settings, part: .artisans).unlocks() }
    }

    private var worn: Style { model.settings.style(model.inForce.look) ?? .night }
}
