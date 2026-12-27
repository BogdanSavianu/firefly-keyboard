import AVFAudio
import KeyboardModel
import Testing
import UIKit

/// The page that listens for the keyboard, with the tone that the simulator gives in place of a microphone.
@MainActor @Suite struct MicrophoneTests {
    private final class Heard {
        var parts = 0, sounds = 0, closed = 0, failed = 0, reopened = 0
    }

    private func wait(_ seconds: Double = 8, until isDone: () -> Bool) async throws -> Bool {
        for _ in 0..<Int(seconds * 20) where !isDone() { try await Task.sleep(for: .milliseconds(50)) }
        return isDone()
    }

    /// Another sound on the phone may end the track, or stop the context, at any time.
    @Test(.enabled(if: AVAudioApplication.shared.recordPermission == .granted, "The app may not use the microphone"))
    func itOpensAgainWhenItGoesSilent() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        let (microphone, heard) = (Microphone(), Heard())
        microphone.place = window
        microphone.reopened = { heard.reopened += 1 }
        microphone.tell = {
            switch $0 {
            case .heard(let sound, _): (heard.parts, heard.sounds) = (heard.parts + 1, heard.sounds + (sound.contains { $0 != 0 } ? 1 : 0))
            case .microphoneClosed: heard.closed += 1
            case .microphoneFailed: heard.failed += 1
            default: break
            }
        }
        microphone.open(1)
        #expect(try await wait { heard.sounds > 5 })
        for (count, trouble) in ["open.stream.getAudioTracks()[0].stop()", "open.source.disconnect()", "open.context.suspend()"].enumerated() {
            let page = try #require(microphone.page)
            _ = try await page.evaluateJavaScript(trouble + "; 0")
            try await Task.sleep(for: .milliseconds(200))
            let before = heard.sounds
            #expect(try await wait { heard.sounds > before + 5 }, "\(trouble)")
            // A context that only stopped goes on with the same microphone.
            #expect(heard.reopened == min(count + 1, 2), "\(trouble)")
        }
        microphone.close(1)
        #expect(try await wait { heard.closed == 1 })
        let after = heard.parts
        try await Task.sleep(for: .milliseconds(600))
        #expect(heard.parts == after && heard.failed == 0)
        microphone.drop()
        window.isHidden = true
    }
}
