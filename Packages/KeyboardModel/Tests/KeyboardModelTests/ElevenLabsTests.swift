import AVFAudio
import Foundation
import Testing

@testable import KeyboardModel

/// Nothing here goes online: the answers are made here.
@Suite(.serialized) struct ElevenLabsTests {
    private final class Server: URLProtocol {
        nonisolated(unsafe) static var answer: (URLRequest, Data) throws -> (Int, String) = { _, _ in (500, "") }
        nonisolated(unsafe) static var asked = 0
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            Self.asked += 1
            var body = Data()
            if let stream = request.httpBodyStream {
                stream.open()
                var part = [UInt8](repeating: 0, count: 65_536)
                while case let count = stream.read(&part, maxLength: part.count), count > 0 { body.append(contentsOf: part.prefix(count)) }
            }
            do {
                let (code, text) = try Self.answer(request, body)
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(text.utf8))
                client?.urlProtocolDidFinishLoading(self)
            } catch { client?.urlProtocol(self, didFailWithError: error) }
        }
    }

    private static func cloud(_ key: String) -> ElevenLabs {
        let ways = URLSessionConfiguration.ephemeral
        ways.protocolClasses = [Server.self]
        return ElevenLabs(key: key, ways: ways)!
    }
    private static let cloud = cloud("example"), router = cloud("sk-or-example")
    private static let voice = (0..<16_000).map { Int16(3000 * sin(Double($0) / 9)) }

    @Test func soundGoesOutAndWordsComeBack() async throws {
        nonisolated(unsafe) var seen: (URLRequest, Data)?
        Server.answer = { request, body in
            seen = (request, body)
            return (200, #"{"language_code":"ron","text":" Mă auzi?\n Da. ","words":[]}"#)
        }
        #expect(try await Self.cloud.words(in: Self.voice, languages: ["ro", "en", "de"], detector: nil) == "Mă auzi? Da.")
        let (request, body) = try #require(seen)
        #expect(request.url == ElevenLabs.Seller.elevenLabs.address && request.httpMethod == "POST" && request.value(forHTTPHeaderField: "xi-api-key") == "example")
        #expect(request.url?.scheme == "https" && request.value(forHTTPHeaderField: "User-Agent") == "Keyboard")
        let text = String(decoding: body, as: UTF8.self)
        for (name, value) in [("model_id", "scribe_v3"), ("file_format", "pcm_s16le_16"), ("language_code", "ro"), ("secondary_language_codes", "en"), ("secondary_language_codes", "de")] {
            #expect(text.contains("name=\"\(name)\"\r\n\r\n\(value)\r\n"))
        }
        // The sound is whole.
        let sound = SpeechReader.evened(Self.voice[...]).map(\.littleEndian).withUnsafeBytes { Data($0) }
        #expect(body.range(of: sound) != nil)
        #expect((8.0...9).contains(request.timeoutInterval))
    }

    /// Their key goes to them, and the sound as a file that says what it is.
    @Test func openRouterPassesItOn() async throws {
        nonisolated(unsafe) var seen: (URLRequest, Data)?
        Server.answer = { request, body in
            seen = (request, body)
            return (200, #"{"text":"Mă auzi?","usage":{"seconds":1,"cost":0.00006}}"#)
        }
        #expect(try await Self.router.words(in: Self.voice, languages: ["ro", "en", "nb"], detector: nil) == "Mă auzi?")
        let (request, body) = try #require(seen)
        #expect(request.url?.absoluteString == "https://openrouter.ai/api/v1/audio/transcriptions" && request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-or-example" && request.value(forHTTPHeaderField: "xi-api-key") == nil)
        let text = String(decoding: body, as: UTF8.self)
        for (name, value) in [("model", "elevenlabs/scribe-v3"), ("language", "ro")] { #expect(text.contains("name=\"\(name)\"\r\n\r\n\(value)\r\n")) }
        let provider = try #require(text.firstMatch(of: /name="provider"\r\n\r\n(.*?)\r\n/)?.output.1)
        let wishes = try #require(try JSONSerialization.jsonObject(with: Data(provider.utf8)) as? [String: Any])
        // The app promises both: only ElevenLabs, and nobody keeps it.
        #expect(wishes["only"] as? [String] == ["elevenlabs"] && wishes["zdr"] as? Bool == true && wishes["data_collection"] as? String == "deny" && wishes.count == 4)
        let options = (wishes["options"] as? [String: [String: Any]])?["elevenlabs"]
        #expect(options?["secondary_language_codes"] as? [String] == ["en", "no"] && options?["tag_audio_events"] as? Bool == false && options?.count == 2)
        // A player on the Mac reads the file: all of it, one channel, 16 kHz.
        let start = try #require(body.range(of: Data("RIFF".utf8))?.lowerBound), file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
        try body[start..<(start + 44 + Self.voice.count * 2)].write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let sound = try AVAudioFile(forReading: file, commonFormat: .pcmFormatInt16, interleaved: true)
        #expect(sound.length == Self.voice.count && sound.fileFormat.sampleRate == 16_000 && sound.fileFormat.channelCount == 1)
        #expect(body.range(of: Data("filename=\"speech.wav\"".utf8)) != nil && body[(start + 44 + Self.voice.count * 2)...].starts(with: Data("\r\n--".utf8)))
    }

    /// What isn't surely a key of theirs goes to nobody.
    @Test func aKeyGoesOnlyWhereItIsFrom() {
        for key in ["sk_0123abcdef", "0123456789abcdef"] { #expect(ElevenLabs.Seller(key: key) == .elevenLabs) }
        #expect(ElevenLabs.Seller(key: "sk-or-v1-0123abcdef") == .openRouter)
        for text in ["", "OPENROUTER_API_KEY=sk-or-v1-01", "Bearer sk-or-v1-01", "\"sk-or-v1-01\"", "sk-or-", "sk-proj-01", "sk-or-v1-01\nsk_01", "sk-or-v1-01 "] {
            #expect(ElevenLabs.Seller(key: text) == nil && ElevenLabs(key: text) == nil)
        }
    }

    @Test func oneLanguageHasNoOthers() {
        let (_, body) = Self.router.request(for: Self.voice, ["ro"])
        #expect(!String(decoding: body, as: UTF8.self).contains("secondary_language_codes"))
    }

    @Test func aLongSoundIsWholeToo() {
        let long = (0..<Dictation.rate * 5 / 2).map { Int16(3000 * sin(Double($0) / 9)) }
        let (request, body) = Self.cloud.request(for: long, ["nb"], boundary: "b")
        #expect(body.range(of: SpeechReader.evened(long[...]).map(\.littleEndian).withUnsafeBytes { Data($0) }) != nil)
        #expect(body.suffix(9) == Data("\r\n--b--\r\n".utf8) && request.timeoutInterval > 8)
        #expect(String(decoding: body, as: UTF8.self).contains("name=\"language_code\"\r\n\r\nno\r\n"))
    }

    /// The keyboard may go away between two steps of a question. A closed session that is asked something ends the whole process.
    @Test func itCanBeLetGoAtAnyTime() async {
        Server.answer = { _, _ in (200, #"{"text":"da"}"#) }
        for wait in 0..<200 {
            let ways = URLSessionConfiguration.ephemeral
            ways.protocolClasses = [Server.self]
            var cloud: ElevenLabs? = ElevenLabs(key: "example", ways: ways)
            let reading = Task.detached { [cloud] in try? await cloud?.words(in: Self.voice, languages: ["ro"], detector: nil) }
            cloud = nil
            if wait % 3 != 0 { try? await Task.sleep(for: .microseconds(wait * 7)) }
            reading.cancel()
            _ = await reading.value
        }
    }

    @Test func romanianLettersHaveACommaBelow() throws {
        #expect(try ElevenLabs.text(in: Data(#"{"text":"Ştii că ţi-am zis aşa, Ţară"}"#.utf8), code: 200) == "Știi că ți-am zis așa, Țară")
    }

    @Test func whatGoesWrongIsTold() async {
        func problem(_ cloud: ElevenLabs = Self.cloud, _ answer: @escaping (URLRequest, Data) throws -> (Int, String)) async -> Dictation.Problem? {
            Server.answer = answer
            do {
                _ = try await cloud.words(in: Self.voice, languages: ["ro"], detector: nil)
                return nil
            } catch { return Dictation.Problem(error) }
        }
        #expect(await problem { _, _ in throw URLError(.notConnectedToInternet) } == .offline)
        #expect(await problem { _, _ in throw URLError(.timedOut) } == .offline)
        #expect(await problem { _, _ in (401, #"{"detail":{"status":"invalid_api_key","message":"Invalid API key"}}"#) } == .wrongKey)
        #expect(await problem { _, _ in (401, #"{"detail":{"status":"quota_exceeded","message":"…"}}"#) } == .noCredit)
        #expect(await problem { _, _ in (422, #"{"detail":[{"loc":["body"],"msg":"…","type":"…"}]}"#) } == .notWritten)
        #expect(await problem { _, _ in (200, "<html>") } == .notWritten)
        #expect(await problem(Self.router) { _, _ in (401, #"{"error":{"code":401,"message":"User not found."}}"#) } == .wrongKey)
        #expect(await problem(Self.router) { _, _ in (402, #"{"error":{"code":402,"message":"Insufficient credits."}}"#) } == .noCredit)
        #expect(await problem(Self.router) { _, _ in (403, #"{"error":{"code":403,"message":"Key limit exceeded (total limit)."}}"#) } == .noCredit)
        #expect(await problem(Self.router) { _, _ in (403, #"{"error":{"code":403,"message":"Only management keys can do this"}}"#) } == .wrongKey)
        #expect(await problem(Self.router) { _, _ in (502, #"{"error":{"code":502,"message":"Provider returned error"}}"#) } == .notWritten)
    }

    /// There is credit, but too much of it is set aside for questions that are still open.
    @Test func aBusyOneIsAskedAgain() async throws {
        let busy = #"{"error":{"code":402,"message":"This request would exceed your available credits.","metadata":{"reason":"in_flight_budget_exhausted"}}}"#
        nonisolated(unsafe) var times = 0
        Server.answer = { _, _ in
            times += 1
            return times < 3 ? (402, busy) : (200, #"{"text":"Da."}"#)
        }
        #expect(try await Self.router.words(in: Self.voice, languages: ["ro"], detector: nil) == "Da." && times == 3)
        Server.answer = { _, _ in (402, busy) }
        await #expect(throws: ElevenLabs.Failure.busy) { try await Self.router.words(in: Self.voice, languages: ["ro"], detector: nil) }
        #expect(Dictation.Problem(ElevenLabs.Failure.busy) == .notWritten, "there is credit")
    }

    @Test func aStoppedOneIsNoProblem() async {
        Server.answer = { _, _ in throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await Self.cloud.words(in: Self.voice, languages: [], detector: nil) }
    }

    /// Nobody spoke: nothing leaves the phone.
    @Test func anEmptyRoomStaysHere() async throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Keyboard/Speech")
        var random = SplitMix(1)
        let room = (0..<48_000).map { _ in Int16.random(in: -60...60, using: &random) }
        Server.answer = { _, _ in (200, #"{"text":"Thank you."}"#) }
        let before = Server.asked
        #expect(try await Self.cloud.words(in: room, languages: ["ro"], detector: VoiceDetector(folder.appending(path: "voice.mlmodelc"))) == "")
        #expect(Server.asked == before)
    }

    /// The cloud has to be chosen: older settings, and unknown services of newer ones, stay with the phone.
    @Test func thePhoneWritesUnlessToldOtherwise() throws {
        #expect(Settings().speechService == .phone)
        for old in ["{}", #"{"speechService":"somebody"}"#] { #expect(try JSONDecoder().decode(Settings.self, from: Data(old.utf8)).speechService == .phone) }
        var settings = Settings()
        settings.speechService = .elevenLabs
        settings.reset(.dictation)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).speechService == .elevenLabs, "the reset is for the colors")
    }
}
