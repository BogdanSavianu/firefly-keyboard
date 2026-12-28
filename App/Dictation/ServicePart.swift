import KeyboardModel
import SwiftUI

/// Who writes what is said: the phone, or a service in the cloud for somebody who allows it and has a key of their own.
struct ServicePart: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.unlock) private var unlock
    @State private var asks = false
    /// Where the kept key is from.
    @State private var kept: ElevenLabs.Seller?
    @State private var key = ""
    @State private var checking: Task<Void, Never>?
    @State private var problem: LocalizedStringKey?
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 8) {
            Panel(title: "Written by") { KeyChoices(values: SpeechService.allCases, chosen: service, isLocked: { $0 != .phone && isLocked }) { $0.title } }
            if model.inForce.speechService == .phone {
                Note("Your voice stays on this phone.")
            } else {
                if seller == .openRouter {
                    Note("What you say is sent through OpenRouter to ElevenLabs, on condition that neither keeps it. OpenRouter charges your account.")
                } else {
                    Note("What you say is sent to ElevenLabs, which may keep it and charges your account.")
                }
                keyPart
            }
        }
        .confirmationDialog("Send your voice to ElevenLabs?", isPresented: $asks, titleVisibility: .visible) {
            Button("Allow") { withAnimation { model.settings.speechService = .elevenLabs } }
        } message: {
            Text("What you dictate goes to ElevenLabs over the internet, through OpenRouter if your key is from there. They may keep it. What you type never does.")
        }
        .onAppear { kept = ServiceKey.read().flatMap(ElevenLabs.Seller.init) }
        .onDisappear { checking?.cancel() }
        if model.inForce.speechService != .phone { CleanUpPart(isPossible: kept?.cleansUp ?? false) }
    }

    private var isLocked: Bool { !model.settings.pass.includes(.cloud) }

    private var service: Binding<SpeechService> {
        Binding { model.inForce.speechService } set: { new in
            guard new != model.inForce.speechService else { return }
            if new == .phone { return withAnimation { (model.settings.speechService, model.settings.cleansSpeech) = (.phone, false) } }
            // Allowed before it was locked, it is back by itself.
            if isLocked { unlock(.cloud) { if model.settings.speechService == .phone { asks = true } } } else { asks = true }
        }
    }

    /// Told as soon as a key is pasted, before it is used.
    private var seller: ElevenLabs.Seller? { kept ?? ElevenLabs.Seller(key: typed) }

    @ViewBuilder private var keyPart: some View {
        Plate(columns: 1) {
            if kept != nil {
                KeyButton(title: "Remove your key", symbol: "key.slash", isDestructive: true) {
                    ServiceKey.delete()
                    // The next key is asked about again.
                    (kept, model.settings.cleansSpeech) = (nil, false)
                }
            } else {
                Entry {
                    SecureField("ElevenLabs or OpenRouter key", text: $key).textContentType(nil).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($isTyping).submitLabel(.done).onSubmit(save)
                }
                KeyButton(title: checking == nil ? "Save" : "Checking…", symbol: "checkmark", action: save).disabled(typed.isEmpty || checking != nil)
                KeyButton(title: "Get a key from ElevenLabs", symbol: "arrow.up.right") { open("https://elevenlabs.io/app/developers/api-keys") }
                KeyButton(title: "Get a key from OpenRouter", symbol: "arrow.up.right") { open("https://openrouter.ai/keys") }
            }
        }
        if let problem { Note(problem, isWrong: true) } else if kept == nil, SpeechDownload.shared.isHere { Note("Without a key, the phone writes it.") }
    }

    private func open(_ address: String) { if let url = URL(string: address) { openURL(url) } }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Only one that works is kept.
    private func save() {
        guard !typed.isEmpty, checking == nil else { return }
        // What comes of it would stand behind the keyboard.
        (isTyping, problem) = (false, nil)
        guard let seller = ElevenLabs.Seller(key: typed), let cloud = ElevenLabs(key: typed) else {
            problem = "This is no key from ElevenLabs or OpenRouter."
            return
        }
        checking = Task { [typed, languages = model.settings.languages] in
            do {
                try await cloud.check(languages)
                guard !Task.isCancelled else { return }
                (kept, key) = (ServiceKey.write(typed) ? seller : nil, "")
                if kept == nil { problem = "The key couldn’t be saved." }
            } catch {
                switch error as? ElevenLabs.Failure {
                case .offline: problem = "No connection."
                case .refused where seller == .elevenLabs: problem = "ElevenLabs refused this key. It has to allow Speech to Text."
                case .refused: problem = "OpenRouter refused this key."
                case .noCredit: problem = "This key has no credit left."
                case .busy: problem = "\(seller.name) is busy. Try again in a minute."
                case .failed: problem = "\(seller.name) didn’t answer as expected."
                case nil: break
                }
            }
            checking = nil
        }
    }
}
