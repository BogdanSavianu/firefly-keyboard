#if MICTEST
    import KeyboardModel
    import UIKit
    import WebKit

    /// Dictation, only in test builds and only when switched on in the app: tap, speak, tap, and the words are written. iOS gives a keyboard no
    /// microphone, but a web page inside it may have the app's. The way is Hex's (MIT). The sound stays in memory and goes with the run.
    final class MicrophoneTest: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        /// Writes the words, unless the field is another one than when it began.
        var write: (String) -> Void = { _ in }
        /// Which field this is.
        var field: () -> UUID? = { nil }

        private let button = UIButton(type: .system)
        private var page: WKWebView?
        private var run: SpeechTest?
        private var place: UUID?
        private var pressed = 0.0
        private var rate = SpeechReader.rate
        private var sound: [Float] = []
        private var reader: SpeechReader?
        /// One for the whole process: two models at once would be too much.
        private static var loading: Task<SpeechReader, any Error>?
        private var writing: Task<Void, Never>?
        private var watching: Task<Void, Never>?
        private static let longest = 60.0
        /// What loading needs to be free, after Hex's figures on a phone. In MB.
        private static let toLoad = 60.0

        func add(to view: UIView) {
            guard SpeechTest.isOn.read() == true, SpeechTest.hasModel else { return }
            button.configuration = .filled()
            button.configuration?.contentInsets = .init(top: 4, leading: 8, bottom: 4, trailing: 8)
            button.accessibilityIdentifier = "mic-test"
            button.addTarget(self, action: #selector(tap), for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(button)
            NSLayoutConstraint.activate([
                button.topAnchor.constraint(equalTo: view.topAnchor, constant: 4), button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                button.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.5),
            ])
            button.configuration?.titleLineBreakMode = .byTruncatingTail
            // Until the field is known.
            button.isHidden = true
            say("Speak")
        }

        /// It never listens in a private field, nor goes on listening in another one, and it lies on no key.
        func fieldChanged(isAllowed: Bool) {
            button.isHidden = !isAllowed
            if run != nil, !isAllowed || place != field() { leave() }
        }

        @objc private func tap() {
            switch run?.stage {
            case nil: begin()
            case .listening: stop()
            // It takes too long, or something hangs.
            default: leave()
            }
        }

        private func begin() {
            let now = HealthKeeper.used.megabytes
            var new = SpeechTest()
            (new.before, new.most, new.leastLeft) = (now, now, Self.left)
            (run, pressed, sound, place) = (new, CACurrentMediaTime(), [], field())
            note { _ in }
            say("Starting…")
            watch()
            guard load() else { return end(.stopped) }
            if let page { page.evaluateJavaScript("begin()"); return }
            let setup = WKWebViewConfiguration()
            setup.websiteDataStore = .nonPersistent()
            setup.userContentController.add(self, name: "sound")
            let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: setup)
            page.alpha = 0.02
            page.isUserInteractionEnabled = false
            page.navigationDelegate = self
            page.uiDelegate = self
            button.superview?.addSubview(page)
            // Nothing is loaded from anywhere: a page has a microphone only at a secure address, so it gets a made-up one.
            page.loadHTMLString(Self.source, baseURL: URL(string: "https://microphone.invalid/"))
            self.page = page
        }

        private func stop() {
            note { $0.stage = .waitingForModel }
            say("Writing…")
            page?.evaluateJavaScript("end()")
            let began = run?.began
            Task {
                try? await Task.sleep(for: .seconds(3))
                // The page hangs. Without it the microphone is off.
                guard run?.began == began, writing == nil else { return }
                closePage()
                transcribe()
            }
        }

        private func closePage() {
            page?.configuration.userContentController.removeAllScriptMessageHandlers()
            page?.removeFromSuperview()
            page = nil
        }

        /// While one speaks, so that the words are there sooner.
        /// - Returns: false when there is no room for it. Then speaking would be for nothing.
        private func load() -> Bool {
            guard reader == nil else { return true }
            guard let folder = SpeechTest.model, SpeechTest.hasModel else { note { $0.problem = "No model" }; return false }
            guard Self.left >= Self.toLoad else { note { $0.problem = "Too little memory" }; return false }
            let (start, before, began) = (CACurrentMediaTime(), Self.loading, run?.began)
            before?.cancel()
            note { $0.isLoading = true }
            let task = Task {
                _ = await before?.result
                try Task.checkCancellation()
                #if targetEnvironment(simulator)
                    return try await SpeechReader(folder, usesChip: false)
                #else
                    return try await SpeechReader(folder)
                #endif
            }
            Self.loading = task
            Task {
                let result = await task.result
                if Self.loading == task { Self.loading = nil }
                guard run?.began == began else { return }
                switch result {
                case .success(let new):
                    reader = new
                    note { ($0.load, $0.isLoading) = (CACurrentMediaTime() - start, false) }
                case .failure(let error): note { ($0.problem, $0.isLoading) = ("Not loaded: \(error.localizedDescription)", false) }
                }
            }
            return true
        }

        private func transcribe() {
            guard writing == nil, run != nil else { return }
            var sound = sound
            self.sound = []
            #if targetEnvironment(simulator)
                // The simulator hears only a tone. A sentence put beside the model, 16-bit at 16 kHz, takes its place.
                if let file = Shared.folder?.appending(path: "sentence.pcm"), let data = try? Data(contentsOf: file) {
                    sound = data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
                }
            #endif
            writing = Task { [sound] in
                // A memory warning may have taken it.
                if reader == nil, Self.loading == nil, run?.problem == nil { _ = load() }
                while run?.isLoading == true, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
                guard !Task.isCancelled else { return }
                if let reader {
                    note { $0.stage = .writing }
                    let start = CACurrentMediaTime()
                    do {
                        let text = try await reader.words(in: sound)
                        guard !Task.isCancelled else { return }
                        note { ($0.writing, $0.words) = (CACurrentMediaTime() - start, text.split(separator: " ").count) }
                        if text.isEmpty { note { $0.problem = "No words heard" } }
                        else if place == field() { write(text + " ") }
                        else { note { $0.problem = "Another field" } }
                    } catch { note { $0.problem = "Not written: \(error.localizedDescription)" } }
                }
                end(.done)
            }
        }

        private func end(_ stage: SpeechTest.Stage) {
            guard let last = run else { return }
            note { $0.stage = stage }
            say(last.problem ?? last.writing.map { String(format: "Speak again · %.1f s", $0) } ?? "Speak")
            NSLog("MICTEST %@", String(describing: run))
            watching?.cancel()
            (run, writing, watching, sound) = (nil, nil, nil, [])
        }

        /// The microphone and the model go with the keyboard.
        func leave() {
            if reader == nil { Self.loading?.cancel() }
            writing?.cancel()
            closePage()
            reader = nil
            end(.stopped)
        }

        func warned() {
            // Not written down at once: iOS can send a hundred in a second.
            change { $0.warnings += 1 }
            if writing == nil { reader = nil }
        }

        func webView(_ page: WKWebView, didFinish navigation: WKNavigation!) { if run?.stage == .starting { page.evaluateJavaScript("begin()") } }
        func webViewWebContentProcessDidTerminate(_ page: WKWebView) {
            note { $0.problem = "iOS ended the page" }
            leave()
        }
        func webView(
            _ page: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
        ) { decisionHandler(type == .microphone ? .grant : .deny) }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let told = message.body as? [String: Any], run != nil, writing == nil else { return }
            if let wrong = told["error"] as? String {
                note { $0.problem = wrong }
                return end(.stopped)
            }
            if told["ended"] != nil {
                if rate != SpeechReader.rate { note { $0.problem = "Sound at \(rate)" } }
                return transcribe()
            }
            if let rate = told["rate"] as? Double { self.rate = rate }
            guard let text = told["sound"] as? String, let data = Data(base64Encoded: text) else { return }
            let part = data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float(Int16(littleEndian: $0)) / 32768 } }
            sound += part
            let (seconds, loud) = (Double(sound.count) / rate, Double(part.lazy.map(abs).max() ?? 0))
            let isFirst = run?.microphone == nil
            change { ($0.seconds, $0.loudest) = (seconds, max($0.loudest, loud)) }
            if isFirst { note { ($0.microphone, $0.stage) = (CACurrentMediaTime() - pressed, $0.stage == .starting ? .listening : $0.stage) } }
            guard run?.stage == .listening else { return }
            say(String(format: "Stop · %.0f s", seconds))
            if seconds >= Self.longest { stop() }
        }

        /// Kept at once: what was going on when iOS ends the keyboard can't be written down afterwards.
        private func note(_ change: (inout SpeechTest) -> Void) {
            self.change(change)
            run?.keep()
        }

        private func change(_ change: (inout SpeechTest) -> Void) {
            guard var changed = run else { return }
            change(&changed)
            run = changed
        }

        private func watch() {
            watching?.cancel()
            watching = Task {
                while !Task.isCancelled {
                    let (used, left) = (HealthKeeper.used.megabytes, Self.left)
                    change { ($0.most, $0.leastLeft) = (max($0.most, used), min($0.leastLeft, left)) }
                    try? await Task.sleep(for: .milliseconds(30))
                }
            }
        }

        private func say(_ text: String) { button.configuration?.title = text }

        private static var left: Double {
            #if targetEnvironment(simulator)
                1000
            #else
                Double(os_proc_available_memory()) / 1_048_576
            #endif
        }

        private static let source = """
            <!doctype html><script>
            let context, stream, node, wanted = false;
            const tell = (what) => webkit.messageHandlers.sound.postMessage(what);
            async function begin() {
              wanted = true;
              try {
                stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
                if (!wanted) return end();
                context = new AudioContext({ sampleRate: 16000 });
                await context.resume();
                tell({ rate: context.sampleRate });
                node = context.createScriptProcessor(2048, 1, 1);
                node.onaudioprocess = (event) => {
                  const sound = event.inputBuffer.getChannelData(0);
                  const small = new Int16Array(sound.length);
                  for (let i = 0; i < sound.length; i++) small[i] = Math.max(-1, Math.min(1, sound[i])) * 32767;
                  tell({ sound: btoa(String.fromCharCode(...new Uint8Array(small.buffer))) });
                };
                context.createMediaStreamSource(stream).connect(node);
                node.connect(context.destination);
              } catch (error) { await end(true); tell({ error: error.name + ": " + error.message }); }
            }
            async function end(failed) {
              wanted = false;
              // The last word is still on its way.
              if (node) await new Promise((done) => setTimeout(done, 300));
              if (node) node.disconnect();
              if (stream) stream.getTracks().forEach((track) => track.stop());
              if (context) await context.close();
              context = stream = node = null;
              if (!failed) tell({ ended: true });
            }
            </script>
            """
    }
#endif
