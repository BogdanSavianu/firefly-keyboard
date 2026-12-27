import SwiftUI

struct SetupView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Panels {
            Plate(columns: 1) {
                Steps(steps)
                KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Note("Nothing you type leaves your phone. What you dictate does only if you allow it.")
            Note("Full Access is optional. It turns on haptics, dictation and the clipboard history.")
        }
        .onStage()
        .navigationTitle("Turn on the keyboard")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var steps: [LocalizedStringKey] {
        ["Open the iPhone's Settings, then Keyboards", "Turn on Firefly", "In any app, hold the globe and pick Firefly"]
    }
}
