import KeyboardModel
import UIKit
import WebKit

/// iOS gives a keyboard no microphone, but a web page inside it may have the app's. The way is Hex's (MIT). Nothing is loaded from anywhere, and
/// the sound stays in memory.
final class Microphone: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var tell: (Dictation.Event) -> Void = { _ in }
    /// It went silent, and is opened again.
    var reopened: () -> Void = {}
    /// Where the page can be. It has to be in a window.
    weak var place: UIView?
    private(set) var page: WKWebView?
    /// It has begun to listen, or will once the page is there.
    private var wanted: Int?
    /// Its last sound is on the way.
    private var closing: Int?
    private var (opened, closed) = (0, 0)
    private var isReady = false

    func open(_ round: Int) {
        wanted = round
        later(8) { [weak self] in
            // The page never came, or iOS doesn't give the microphone away.
            guard let self, wanted == round, opened < round else { return }
            drop()
            tell(.microphoneFailed(round: round))
        }
        if let page {
            if isReady { page.evaluateJavaScript("begin(\(round))") }
            return
        }
        guard let place else { return tell(.microphoneFailed(round: round)) }
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        setup.userContentController.add(Ear(self), name: "sound")
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: setup)
        page.alpha = 0.02
        page.isUserInteractionEnabled = false
        page.accessibilityElementsHidden = true
        (page.navigationDelegate, page.uiDelegate) = (self, self)
        place.addSubview(page)
        // A page has a microphone only at a secure address, so it gets a made-up one.
        page.loadHTMLString(Self.source, baseURL: URL(string: "https://microphone.invalid/"))
        self.page = page
    }

    /// The last word is still on its way.
    func close(_ round: Int) {
        guard wanted == round else { return }
        (wanted, closing) = (nil, round)
        guard let page, isReady else {
            drop()
            return tell(.microphoneClosed(round: round))
        }
        page.evaluateJavaScript("end(\(round))")
        later(2) { [weak self] in
            // The page hangs. Without it the microphone is off.
            guard let self, self.page === page, closed < round else { return }
            let next = wanted
            drop()
            tell(.microphoneClosed(round: round))
            if let next { tell(.microphoneFailed(round: next)) }
        }
    }

    func drop() {
        (wanted, closing, isReady) = (nil, nil, false)
        page?.configuration.userContentController.removeAllScriptMessageHandlers()
        page?.stopLoading()
        page?.removeFromSuperview()
        page = nil
    }

    private func later(_ seconds: Double, _ act: @escaping () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            act()
        }
    }

    func webView(_ page: WKWebView, didFinish navigation: WKNavigation!) {
        guard page === self.page else { return }
        isReady = true
        if let wanted { page.evaluateJavaScript("begin(\(wanted))") }
    }

    func webViewWebContentProcessDidTerminate(_ page: WKWebView) {
        guard page === self.page else { return }
        let (wanted, closing) = (wanted, closing)
        drop()
        if let closing { tell(.microphoneClosed(round: closing)) }
        if let wanted { tell(.microphoneFailed(round: wanted)) }
    }

    func webView(
        _ page: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
    ) { decisionHandler(type == .microphone ? .grant : .deny) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let told = message.body as? [String: Any], let round = told["round"] as? Int else { return }
        if told["again"] != nil { return reopened() }
        if told["failed"] != nil { return tell(.microphoneFailed(round: round)) }
        if told["opened"] != nil {
            opened = max(opened, round)
            return tell(.microphoneOpened(round: round))
        }
        if told["closed"] != nil {
            closed = max(closed, round)
            if closing == round { closing = nil }
            return tell(.microphoneClosed(round: round))
        }
        guard let text = told["sound"] as? String, let data = Data(base64Encoded: text) else { return }
        tell(.heard(data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map(Int16.init(littleEndian:)) }, round: round))
    }

    /// WebKit holds on to whoever listens to a page.
    private final class Ear: NSObject, WKScriptMessageHandler {
        weak var microphone: Microphone?
        init(_ microphone: Microphone) { self.microphone = microphone }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            microphone?.userContentController(controller, didReceive: message)
        }
    }

    private static let source = """
        <!doctype html><script>
        let now = 0, open = null;
        const tell = (what) => webkit.messageHandlers.sound.postMessage(what);
        const stop = async (one) => {
          if (open === one) open = null;
          if (one.stopped) return;
          one.stopped = true;
          clearInterval(one.watch);
          if (one.node) one.node.disconnect();
          if (one.stream) release(one.stream);
          if (one.context) await one.context.close();
        };
        const listen = () => navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
        const join = (one) => {
          one.source = one.context.createMediaStreamSource(one.stream);
          one.source.connect(one.node);
        };
        const release = (stream) => stream.getTracks().forEach((track) => track.stop());
        // Another sound on the phone, as a call or an alarm, may take the microphone away, and WebKit gives it back late or never. Then it is
        // opened again, as in Hex.
        async function heal(one) {
          if (one.stopped || one.heals) return;
          if (one.context.state !== "running") {
            one.heard = Date.now();
            return one.context.resume().catch(() => {});
          }
          if (one.stream.getAudioTracks()[0].readyState !== "ended" && Date.now() - one.heard < one.wait) return;
          one.heals = true;
          tell({ round: one.round, again: true });
          let isLate = false;
          try {
            const stream = await Promise.race([
              listen().then((stream) => { if (isLate) release(stream); return stream; }),
              new Promise((_, fail) => setTimeout(() => { isLate = true; fail(); }, 5000)),
            ]);
            if (one.stopped) return release(stream);
            const old = one.stream;
            one.stream = stream;
            release(old);
            one.source.disconnect();
            join(one);
          } catch (error) {} finally {
            [one.heals, one.heard, one.wait] = [false, Date.now(), 8000];
          }
        }
        async function begin(round) {
          now = round;
          if (open) stop(open);
          const one = { round, wait: 3000 };
          try {
            one.stream = await listen();
            if (now !== round) return stop(one);
            // From here on the microphone is on, and `end` can switch it off.
            open = one;
            one.context = new AudioContext({ sampleRate: \(Dictation.rate) });
            await one.context.resume();
            if (now !== round) return stop(one);
            if (one.context.sampleRate !== \(Dictation.rate)) throw new Error("rate");
            one.node = one.context.createScriptProcessor(1024, 1, 1);
            one.node.onaudioprocess = (event) => {
              const sound = event.inputBuffer.getChannelData(0);
              // No real microphone gives only zeros.
              if (sound.some((value) => value !== 0)) [one.heard, one.wait] = [Date.now(), 3000];
              const small = new Int16Array(sound.length);
              for (let i = 0; i < sound.length; i++) small[i] = Math.max(-1, Math.min(1, sound[i])) * 32767;
              tell({ round, sound: btoa(String.fromCharCode(...new Uint8Array(small.buffer))) });
            };
            join(one);
            one.node.connect(one.context.destination);
            one.heard = Date.now();
            one.watch = setInterval(() => heal(one), 250);
            tell({ round, opened: true });
          } catch (error) { await stop(one); if (now === round) tell({ round, failed: true }); }
        }
        async function end(round) {
          if (now === round) now = 0;
          const one = open;
          if (one && one.round === round) {
            if (one.node) await new Promise((done) => setTimeout(done, 300));
            await stop(one);
          }
          tell({ round, closed: true });
        }
        </script>
        """
}
