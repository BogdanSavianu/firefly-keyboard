import Foundation

/// Writes down what is said, in the cloud: Scribe by ElevenLabs. The only code of the keyboard that goes online, and only for somebody who
/// chose it in the app and gave it a key of their own.
public final class ElevenLabs: Sendable {
    public enum Failure: Error, Equatable, Sendable { case offline, refused, noCredit, busy, failed }

    /// Who gave the key and is paid. OpenRouter passes the sound on to ElevenLabs.
    public enum Seller: Sendable {
        case elevenLabs, openRouter

        /// Nil for what is no key of theirs, as with something else around it: one company's key must not go to the other.
        public init?(key: String) {
            if key.wholeMatch(of: /sk-or-[A-Za-z0-9_-]+/) != nil { self = .openRouter } else if key.wholeMatch(of: /[A-Za-z0-9_]+/) != nil { self = .elevenLabs } else { return nil }
        }

        public var name: String { self == .elevenLabs ? "ElevenLabs" : "OpenRouter" }

        var address: URL {
            switch self {
            case .elevenLabs: URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!
            case .openRouter: URL(string: "https://openrouter.ai/api/v1/audio/transcriptions")!
            }
        }
    }

    private let key: String, seller: Seller, session: URLSession

    public convenience init?(key: String) { self.init(key: key, ways: .ephemeral) }

    /// - Parameter ways: with an answer of its own in the tests.
    init?(key: String, ways: URLSessionConfiguration) {
        guard let seller = Seller(key: key) else { return nil }
        (self.key, self.seller) = (key, seller)
        // Says nothing about the phone, and keeps nothing.
        ways.httpAdditionalHeaders = ["User-Agent": "Keyboard", "Accept-Language": "en"]
        (ways.httpCookieStorage, ways.urlCache, ways.urlCredentialStorage) = (nil, nil, nil)
        // Somebody waits for the words. Each request says how long without a sign is too long.
        (ways.timeoutIntervalForRequest, ways.timeoutIntervalForResource, ways.waitsForConnectivity) = (60, 120, false)
        session = URLSession(configuration: ways, delegate: NoDetours(), delegateQueue: nil)
    }

    /// Not before the last one who asks it something has gone: a question to a closed session ends the whole keyboard.
    deinit { session.invalidateAndCancel() }

    /// The words in 16 kHz sound. Nothing is sent if nobody speaks in it.
    /// - Parameter languages: those of the keyboard, the likeliest first.
    public func words(in sound: [Int16], languages: [String], detector: VoiceDetector?) async throws -> String {
        if await (try? detector?.hasVoice(in: sound[...])) == false { return "" }
        try Task.checkCancellation()
        return try await send(sound, languages)
    }

    /// Whether the key works, asked as it will be used: half a second of nothing is read.
    public func check(_ languages: [String]) async throws { _ = try await send([Int16](repeating: 0, count: Dictation.rate / 2), languages) }

    private func send(_ sound: [Int16], _ languages: [String]) async throws -> String {
        let (request, body) = request(for: sound, languages)
        for wait in [Duration.milliseconds(700), .seconds(2)] {
            do { return try await send(request, body) } catch Failure.busy { try await Task.sleep(for: wait) }
        }
        return try await send(request, body)
    }

    private func send(_ request: URLRequest, _ body: Data) async throws -> String {
        let (data, answer): (Data, URLResponse)
        do {
            (data, answer) = try await session.upload(for: request, from: body)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw Failure.offline
        }
        return try Self.text(in: data, code: (answer as? HTTPURLResponse)?.statusCode ?? 0)
    }

    func request(for sound: [Int16], _ languages: [String], boundary: String = UUID().uuidString) -> (URLRequest, Data) {
        var request = URLRequest(url: seller.address)
        request.httpMethod = "POST"
        // A longer sound takes longer to read, and says nothing meanwhile.
        request.timeoutInterval = 8 + Double(sound.count) / Double(Dictation.rate) / 10
        request.setValue("multipart/form-data; boundary=" + boundary, forHTTPHeaderField: "Content-Type")
        // Their list has Norwegian under this name.
        let languages = languages.map { $0 == "nb" ? "no" : $0 }
        var fields: [(String, String)], file: String, head = Data()
        switch seller {
        case .elevenLabs:
            request.setValue(key, forHTTPHeaderField: "xi-api-key")
            fields = [("model_id", "scribe_v3"), ("file_format", "pcm_s16le_16"), ("tag_audio_events", "false"), ("timestamps_granularity", "none")]
            if let first = languages.first { fields.append(("language_code", first)) }
            fields += languages.dropFirst().map { ("secondary_language_codes", $0) }
            file = "speech.pcm"
        case .openRouter:
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            fields = [("model", "elevenlabs/scribe-v3")]
            if let first = languages.first { fields.append(("language", first)) }
            fields.append(("provider", Self.passedOn(languages.dropFirst())))
            (file, head) = ("speech.wav", Self.head(for: sound.count))
        }
        var body = Data()
        for (name, value) in fields { body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8) }
        let type = head.isEmpty ? "application/octet-stream" : "audio/wav"
        body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file)\"\r\nContent-Type: \(type)\r\n\r\n".utf8) + head
        // As loud as the phone's model gets it. Part by part: five minutes are 10 MB, and the keyboard has little room for them twice.
        let gain = SpeechReader.gain(for: sound[...])
        body.reserveCapacity(body.count + sound.count * 2 + 100)
        for start in stride(from: 0, to: sound.count, by: Dictation.rate) {
            sound[start..<min(start + Dictation.rate, sound.count)].map { SpeechReader.louder($0, gain).littleEndian }.withUnsafeBytes { body.append(contentsOf: $0) }
        }
        body += Data("\r\n--\(boundary)--\r\n".utf8)
        return (request, body)
    }

    /// Nobody but ElevenLabs may write it, and nobody may keep it: OpenRouter refuses the question if that can't be. The options go on to ElevenLabs.
    private static func passedOn(_ others: ArraySlice<String>) -> String {
        struct Provider: Encodable {
            struct Options: Encodable { var elevenlabs: Scribe }
            struct Scribe: Encodable { var tag_audio_events = false, secondary_language_codes: [String]? }
            var only = ["elevenlabs"], zdr = true, data_collection = "deny", options: Options
        }
        let provider = Provider(options: .init(elevenlabs: .init(secondary_language_codes: others.isEmpty ? nil : Array(others))))
        return (try? JSONEncoder().encode(provider)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The 44 bytes that make plain sound a WAV file: one channel, 16 bits.
    private static func head(for count: Int) -> Data {
        var head = Data()
        func add(_ name: String) { head += Data(name.utf8) }
        func add(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { head.append(contentsOf: $0) } }
        func add(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { head.append(contentsOf: $0) } }
        let bytes = UInt32(count * 2), rate = UInt32(Dictation.rate)
        add("RIFF"); add(36 + bytes); add("WAVE")
        add("fmt "); add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        add("data"); add(bytes)
        return head
    }

    static func text(in data: Data, code: Int) throws -> String {
        struct Answer: Decodable { var text: String }
        if code == 200, let answer = try? JSONDecoder().decode(Answer.self, from: data) {
            // Of our languages only Romanian has these, and with a comma.
            let comma: [Character: Character] = ["ş": "ș", "ţ": "ț", "Ş": "Ș", "Ţ": "Ț"]
            return String(answer.text.map { comma[$0] ?? $0 }).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        struct Wrong: Decodable {
            struct Detail: Decodable {
                struct More: Decodable { var reason: String? }
                var status: String?, message: String?, metadata: More?
            }
            var detail: Detail?, error: Detail?
        }
        let wrong = try? JSONDecoder().decode(Wrong.self, from: data)
        // OpenRouter sets money aside for each question that is still open. With little credit one more has to wait, though there is enough for it.
        if wrong?.error?.metadata?.reason == "in_flight_budget_exhausted" { throw Failure.busy }
        // Both have a second way to say it, with the number of a wrong key: ElevenLabs by a word, OpenRouter for a key with a limit of its own.
        if code == 402 || wrong?.detail?.status == "quota_exceeded" || (code == 403 && wrong?.error?.message?.contains("limit") == true) { throw Failure.noCredit }
        throw code == 401 || code == 403 ? Failure.refused : .failed
    }

    /// The key goes to nobody else.
    private final class NoDetours: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async
            -> URLRequest? { nil }
    }
}

extension Dictation.Problem {
    public init(_ error: any Error) {
        self = switch error as? ElevenLabs.Failure {
        case .offline: .offline
        case .refused: .wrongKey
        case .noCredit: .noCredit
        case .busy, .failed, nil: .notWritten
        }
    }
}
