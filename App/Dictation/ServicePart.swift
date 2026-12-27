import KeyboardModel
import SwiftUI

/// Who writes what is said: the phone, or a service in the cloud for somebody who allows it and has a key of their own.
struct ServicePart: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var asks = false
    @State private var hasKey = false
    @State private var key = ""
    @State private var checking: Task<Void, Never>?
    @State private var problem: LocalizedStringKey?
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 8) {
            Panel(title: "Written by") { KeyChoices(values: SpeechService.allCases, chosen: service) { $0.title } }
            if model.settings.speechService == .phone {
                Note("Your voice stays on this phone.")
            } else {
                Note("What you say is sent to ElevenLabs, which may keep it and charges your account.")
                keyPart
            }
        }
        .confirmationDialog("Send your voice to ElevenLabs?", isPresented: $asks, titleVisibility: .visible) {
            Button("Allow") { withAnimation { model.settings.speechService = .elevenLabs } }
        } message: {
            Text("What you dictate goes to ElevenLabs over the internet, and they may keep it. What you type never does.")
        }
        .onAppear { hasKey = ServiceKey.read() != nil }
        .onDisappear { checking?.cancel() }
    }

    private var service: Binding<SpeechService> {
        Binding { model.settings.speechService } set: { new in
            if new == .phone { withAnimation { model.settings.speechService = .phone } } else if model.settings.speechService == .phone { asks = true }
        }
    }

    @ViewBuilder private var keyPart: some View {
        Plate(columns: 1) {
            if hasKey {
                KeyButton(title: "Remove your key", symbol: "key.slash", isDestructive: true) {
                    ServiceKey.delete()
                    hasKey = false
                }
            } else {
                Entry {
                    SecureField("Your ElevenLabs key", text: $key).textContentType(nil).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($isTyping).submitLabel(.done).onSubmit(save)
                }
                KeyButton(title: checking == nil ? "Save" : "Checking…", symbol: "checkmark", action: save).disabled(typed.isEmpty || checking != nil)
                KeyButton(title: "Get a key", symbol: "arrow.up.right") {
                    if let url = URL(string: "https://elevenlabs.io/app/developers/api-keys") { openURL(url) }
                }
            }
        }
        if let problem { Note(problem, isWrong: true) } else if !hasKey, SpeechDownload.shared.isHere { Note("Without a key, the phone writes it.") }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Only one that works is kept.
    private func save() {
        guard !typed.isEmpty, checking == nil else { return }
        // What comes of it would stand behind the keyboard.
        (isTyping, problem) = (false, nil)
        checking = Task { [typed, languages = model.settings.languages] in
            do {
                try await ElevenLabs(key: typed).check(languages)
                guard !Task.isCancelled else { return }
                (hasKey, key) = (ServiceKey.write(typed), "")
                if !hasKey { problem = "The key couldn’t be saved." }
            } catch {
                switch error as? ElevenLabs.Failure {
                case .offline: problem = "No connection."
                case .refused: problem = "ElevenLabs refused this key. It has to allow Speech to Text."
                case .noCredit: problem = "This key has no credit left."
                case .failed: problem = "ElevenLabs didn’t answer as expected."
                case nil: break
                }
            }
            checking = nil
        }
    }
}
