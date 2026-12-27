#if MICTEST
    import AVFAudio
    import KeyboardModel
    import SwiftUI

    /// Only in test builds: gets the model, shows the button in the keyboard, and lists what each run took.
    struct SpeechTestView: View {
        @Environment(\.scenePhase) private var phase
        @State private var isOn = SpeechTest.isOn.read() ?? false
        @State private var isRefused = false
        @State private var runs: [SpeechTest] = []
        @State private var text = ""
        private let download = SpeechDownload.shared

        var body: some View {
            Panels {
                if download.isHere, isOn {
                    Panel(title: "Try it here", columns: 1) { Entry { TextField("Speak", text: $text, axis: .vertical).lineLimit(3...8) } }
                }
                VStack(spacing: 8) {
                    Plate(columns: 1) {
                        if let share = download.share {
                            Display { ProgressView(value: share) { Text("Downloading \(Int(share * 100)) %").font(.footnote) } }
                            KeyButton(title: "Stop", symbol: "xmark") { download.cancel() }
                        } else if download.isHere {
                            KeySwitch(title: "Show in the keyboard", symbol: "mic", isOn: $isOn, isLow: true)
                            KeyButton(title: "Remove the model", symbol: "trash", isDestructive: true) { download.remove() }
                        } else {
                            KeyButton(title: "Download the model, 633 MB", symbol: "arrow.down") { download.start() }
                        }
                    }
                    if let problem = download.problem { Note("\(problem)", isWrong: true) }
                    if isRefused { Note("Allow the microphone for Firefly in the iPhone’s Settings.", isWrong: true) }
                    Note("It needs Full Access. The first time, getting ready takes up to 20 seconds.")
                }
                ForEach(runs.reversed()) { run in
                    Display {
                        LabeledContent { Text(run.stage.rawValue) } label: { Text(run.began, format: .dateTime) }
                        LabeledContent("Spoken", value: seconds(run.seconds))
                        LabeledContent("Microphone after", value: seconds(run.microphone))
                        LabeledContent("Model ready after", value: run.isLoading ? "still loading" : seconds(run.load))
                        LabeledContent("Written in", value: seconds(run.writing))
                        LabeledContent("Memory", value: "\(Int(run.before)), at most \(Int(run.most)) MB, \(Int(run.leastLeft)) left")
                        if run.warnings > 0 { LabeledContent("Memory warnings", value: run.warnings, format: .number) }
                        if let problem = run.problem { LabeledContent("Problem", value: problem) }
                    }
                }
            }
            .onStage()
            .navigationTitle("Dictation test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ShareLink(item: report).disabled(runs.isEmpty) }
            .onChange(of: isOn) { _, isOn in
                SpeechTest.isOn.write(isOn)
                guard isOn else { return }
                Task { isRefused = !(await AVAudioApplication.requestRecordPermission()) }
            }
            .onChange(of: phase, initial: true) { runs = SpeechTest.runs.read() ?? [] }
            // The keyboard writes its numbers down just after the words.
            .task(id: text) {
                try? await Task.sleep(for: .seconds(0.5))
                runs = SpeechTest.runs.read() ?? []
            }
        }

        private func seconds(_ value: Double?) -> String { value.map { String(format: "%.2f s", $0) } ?? "–" }

        /// Numbers only.
        private var report: String {
            let coder = JSONEncoder()
            coder.dateEncodingStrategy = .iso8601
            return (try? coder.encode(runs)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }
#endif
