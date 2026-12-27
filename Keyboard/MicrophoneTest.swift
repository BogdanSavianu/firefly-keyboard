#if MICTEST
    import UIKit
    import WebKit

    /// Can this keyboard hear? iOS gives a keyboard no microphone, but a web page inside it may have the app's. Only in test builds.
    /// It counts and measures the sound, and keeps none of it. The way is Hex's (MIT).
    final class MicrophoneTest: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        private let button = UIButton(type: .system)
        private var page: WKWebView?
        private var isOn = false
        private var pressed = 0.0
        private var first: Double?
        private var samples = 0
        private var rate = 16_000.0
        private var loudest = 0.0
        private var before = 0.0
        private var most = 0.0

        func add(to view: UIView) {
            button.configuration = .filled()
            button.configuration?.title = "Mic test"
            button.configuration?.contentInsets = .init(top: 4, leading: 8, bottom: 4, trailing: 8)
            button.accessibilityIdentifier = "mic-test"
            button.addTarget(self, action: #selector(tap), for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(button)
            NSLayoutConstraint.activate([
                button.topAnchor.constraint(equalTo: view.topAnchor, constant: 4), button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            ])
        }

        @objc private func tap() {
            isOn.toggle()
            guard isOn else { page?.evaluateJavaScript("end()"); return }
            (pressed, first, samples, loudest, before, most) = (CACurrentMediaTime(), nil, 0, 0, Self.memory, 0)
            say("Starting…")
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

        /// The microphone goes off with the keyboard.
        func leave() {
            page?.configuration.userContentController.removeAllScriptMessageHandlers()
            page?.removeFromSuperview()
            (page, isOn) = (nil, false)
            say("Mic test")
        }

        func webView(_ page: WKWebView, didFinish navigation: WKNavigation!) { if isOn { page.evaluateJavaScript("begin()") } }
        func webViewWebContentProcessDidTerminate(_ page: WKWebView) { leave(); say("iOS ended the page") }
        func webView(
            _ page: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
        ) { decisionHandler(type == .microphone ? .grant : .deny) }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let told = message.body as? [String: Any] else { return }
            if let wrong = told["error"] as? String { isOn = false; return say(wrong) }
            if let rate = told["rate"] as? Double { self.rate = rate }
            guard let count = told["count"] as? Int else {
                if told["ended"] != nil {
                    say(String(format: "%.1f s, loud %.3f, began %.2f s, %.0f→%.0f MB, free %.0f", Double(samples) / rate, loudest, (first ?? pressed) - pressed,
                        before, most, Double(os_proc_available_memory()) / 1_048_576))
                }
                return
            }
            if first == nil { first = CACurrentMediaTime() }
            samples += count
            loudest = max(loudest, told["peak"] as? Double ?? 0)
            most = max(most, Self.memory)
            say(String(format: "%.1f s  %.3f", Double(samples) / rate, told["peak"] as? Double ?? 0))
        }

        private func say(_ text: String) {
            button.configuration?.title = text
            if !isOn { NSLog("MICTEST %@", text) }
        }

        private static var memory: Double {
            var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            _ = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
            }
            return Double(info.phys_footprint) / 1_048_576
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
                node = context.createScriptProcessor(1024, 1, 1);
                node.onaudioprocess = (event) => {
                  const sound = event.inputBuffer.getChannelData(0);
                  let peak = 0;
                  for (const value of sound) peak = Math.max(peak, Math.abs(value));
                  tell({ count: sound.length, peak });
                };
                context.createMediaStreamSource(stream).connect(node);
                node.connect(context.destination);
              } catch (error) { end(); tell({ error: error.name + ": " + error.message }); }
            }
            async function end() {
              wanted = false;
              if (node) node.disconnect();
              if (stream) stream.getTracks().forEach((track) => track.stop());
              if (context) await context.close();
              context = stream = node = null;
              tell({ ended: true });
            }
            </script>
            """
    }
#endif
