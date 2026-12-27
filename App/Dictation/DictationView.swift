import AVFAudio
import KeyboardModel
import SwiftUI

/// Speaking instead of typing: the model it needs, where its microphone is, and the colors of the blocks that move with the voice.
struct DictationView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var isRefused = false
    @State private var asksToRemove = false
    @State private var text = ""
    private let download = SpeechDownload.shared

    var body: some View {
        @Bindable var model = model
        KeyboardPage { isBeside in
            KeyboardPreview(settings: model.settings, showsBar: true, isCut: !isBeside, isListening: model.settings.showsMicrophone)
        } settings: { keyboard in
            Panels {
                keyboard.keyboard
                ServicePart()
                if !download.isHere { getting }
                if isRefused {
                    VStack(spacing: 8) {
                        Plate(columns: 1) {
                            KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                        }
                        Note("Allow the microphone there.", isWrong: true)
                    }
                }
                VStack(spacing: 8) {
                    Panel(title: "Microphone", columns: 1) {
                        KeySwitch(title: "Beside the words", symbol: "mic", isOn: isBesideWords, share: 0.3, isLow: true)
                        KeySwitch(title: "On an action key", symbol: "rectangle.topthird.inset.filled", isOn: isTool, share: 0.6, isLow: true)
                    }
                    Note("It needs Full Access.")
                }
                Panel(title: "Color of the blocks", columns: 3, isChanged: !model.settings.isUsual(.dictation)) { withAnimation { model.settings.reset(.dictation) } } content: {
                    KeyChoices(values: DictationChoice.Colors.allCases, chosen: $model.settings.dictation.colors) { $0.title }
                }
                if model.settings.dictation.colors == .palette {
                    Plate(columns: 4) {
                        let choice = model.settings.dictation
                        ForEach(Palette.allCases, id: \.self) { palette in
                            PaletteKey(palette: palette, custom: choice.color, isChosen: choice.palette == palette) { model.settings.dictation.palette = palette }
                        }
                        if choice.palette == .custom {
                            Display { ColorPicker("My color", selection: $model.settings.dictation.color.color, supportsOpacity: false).font(.subheadline).foregroundStyle(.white) }.wholeRow()
                        }
                    }
                }
                if download.isHere || model.settings.speechService != .phone {
                    Panel(title: "Try it here", columns: 1) { Entry { TextField("Speak", text: $text, axis: .vertical).lineLimit(2...6) } }
                }
                if download.isHere {
                    Plate(columns: 1) { KeyButton(title: "Remove the model", symbol: "trash", isDestructive: true) { asksToRemove = true } }
                }
            }
        }
        .onStage()
        .navigationTitle("Dictation")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove the model? Dictation without internet needs it.", isPresented: $asksToRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { download.remove() }
        }
        .onChange(of: phase, initial: true) { isRefused = AVAudioApplication.shared.recordPermission == .denied }
    }

    @ViewBuilder private var getting: some View {
        VStack(spacing: 8) {
            Plate(columns: 1) {
                if let share = download.share {
                    Display { ProgressView(value: share) { Text("Downloading \(share, format: .percent.precision(.fractionLength(0)))").font(.footnote) } }
                    KeyButton(title: "Stop", symbol: "xmark") { download.cancel() }
                } else {
                    KeyButton(title: "Download the model, \(Text(Int64(SpeechDownload.bytes), format: .byteCount(style: .file)))", symbol: "arrow.down") {
                        ask()
                        download.start()
                    }
                }
            }
            if let problem = download.problem { Note("\(problem)", isWrong: true) } else if model.settings.speechService == .phone {
                Note("It writes down what you say. Only over Wi-Fi.")
            } else {
                Note("It writes when there is no internet.")
            }
        }
    }

    /// Of the look that is worn, by day and by night.
    private var isBesideWords: Binding<Bool> {
        Binding { model.settings.style(dark: scheme == .dark).beside == .microphone } set: { isOn in
            model.settings.putMicrophone(besideWords: isOn)
            if isOn { ask() }
        }
    }

    private var isTool: Binding<Bool> {
        Binding { model.settings.showsTools && model.settings.tools.contains(.dictation) } set: { isOn in
            model.settings.putMicrophone(onTool: isOn)
            if isOn { ask() }
        }
    }

    private func ask() { Task { isRefused = !(await AVAudioApplication.requestRecordPermission()) } }
}
