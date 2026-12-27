import KeyboardModel
import KeyboardViews
import SwiftUI

/// Apple's stickers are in its Emoji keyboard and nowhere else. This is how one tap goes there and back.
struct StickersView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var keyboards = Setup.keyboards

    var body: some View {
        Panels {
            VStack(spacing: 8) {
                Plate(columns: 1) {
                    KeyboardOrder(keyboards: keyboards)
                    if keyboards.stickers == .next {
                        Display {
                            Label { Text("Emoji is right after Firefly.") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                .font(.subheadline.weight(.medium))
                            Text("In Firefly, open the emoji and tap \(Image(uiImage: KeyboardView.stickerSign)) beside the search.").font(.subheadline)
                                .accessibilityLabel("In Firefly, open the emoji and tap the sticker button beside the search.")
                        }
                        .foregroundStyle(.white)
                    } else {
                        Steps(steps)
                        KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
                Note(keyboards.stickers == .next ? "The globe goes to Emoji first, too." : "Apple’s stickers are only in its Emoji keyboard. Then one tap usually goes there, and the globe goes there first, too.")
                if keyboards.stickers == .next {
                    Note(keyboards.comesBack ? "ABC comes back to Firefly." : "ABC goes to Apple’s letters. It comes back to Firefly if you remove Apple’s other keyboards from the list.")
                }
            }
        }
        .onStage()
        .navigationTitle("Stickers")
        .navigationBarTitleDisplayMode(.inline)
        // The list is changed in the Settings app.
        .onChange(of: phase) { withAnimation { keyboards = Setup.keyboards } }
    }

    private var steps: [LocalizedStringKey] {
        let way: LocalizedStringKey = "In the iPhone's Settings, open General, Keyboard, Keyboards"
        return switch keyboards.stickers {
        case .missing where keyboards.needsOnlyEmoji: [way, "Tap Add New Keyboard and choose Emoji"]
        case .missing: [way, "Tap Add New Keyboard and choose Emoji", "Tap Edit and drag Emoji right under Firefly"]
        case .listed, .next: [way, "Tap Edit", "Drag Emoji right under Firefly"]
        }
    }
}
