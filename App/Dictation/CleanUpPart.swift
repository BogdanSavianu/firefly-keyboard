import KeyboardModel
import SwiftUI

/// Whether a language model cleans up what was dictated. That is one more company, so it is asked for apart.
struct CleanUpPart: View {
    @Environment(SettingsModel.self) private var model
    /// Only OpenRouter sells one.
    var isPossible: Bool
    @State private var asks = false

    var body: some View {
        VStack(spacing: 8) {
            Plate(columns: 1) { KeySwitch(title: "Clean up dictation", symbol: "wand.and.sparkles", isOn: cleans, share: 0.8, isLow: true) }
                .disabled(!isPossible)
            if !isPossible {
                Note("It needs a key from OpenRouter.")
            } else if model.settings.cleansSpeech {
                Note("What you said is also sent as text to OpenAI, on condition that it isn’t kept.")
            } else {
                Note("Leaves out “um” and slips.")
            }
        }
        .confirmationDialog("Send your words to OpenAI?", isPresented: $asks, titleVisibility: .visible) {
            Button("Allow") { withAnimation { model.settings.cleansSpeech = true } }
        } message: {
            Text("What you dictate goes through OpenRouter to a language model by OpenAI, on condition that neither keeps it. What you type never does.")
        }
    }

    private var cleans: Binding<Bool> {
        Binding { isPossible && model.settings.cleansSpeech } set: { isOn in
            if isOn { asks = true } else { withAnimation { model.settings.cleansSpeech = false } }
        }
    }
}
