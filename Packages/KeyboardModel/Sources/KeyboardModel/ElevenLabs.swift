import Foundation

/// Writes down what is said, in the cloud: Scribe by ElevenLabs. The only code of the keyboard that goes online, and only for somebody who
/// chose it in the app and gave it a key of their own.
public final class ElevenLabs: Sendable {
    public enum Failure: Error, Equatable, Sendable { case offline, refused, noCredit, failed }

    static let address = URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!
    private let key: String, session: URLSession

    public convenience init(key: String) { self.init(key: key, ways: .ephemeral) }

    /// - Parameter ways: with an answer of its own in the tests.
    init(key: String, ways: URLSessionConfiguration) {
        self.key = key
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
        var request = URLRequest(url: Self.address)
        request.httpMethod = "POST"
        // A longer sound takes longer to read, and says nothing meanwhile.
        request.timeoutInterval = 8 + Double(sound.count) / Double(Dictation.rate) / 10
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("multipart/form-data; boundary=" + boundary, forHTTPHeaderField: "Content-Type")
        var fields = [("model_id", "scribe_v3"), ("file_format", "pcm_s16le_16"), ("tag_audio_events", "false"), ("timestamps_granularity", "none")]
        // Their list has Norwegian under this name.
        let languages = languages.map { $0 == "nb" ? "no" : $0 }
        if let first = languages.first { fields.append(("language_code", first)) }
        fields += languages.dropFirst().map { ("secondary_language_codes", $0) }
        var body = Data()
        for (name, value) in fields { body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8) }
        body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.pcm\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8)
        // As loud as the phone's model gets it. Part by part: five minutes are 10 MB, and the keyboard has little room for them twice.
        let gain = SpeechReader.gain(for: sound[...])
        body.reserveCapacity(body.count + sound.count * 2 + 100)
        for start in stride(from: 0, to: sound.count, by: Dictation.rate) {
            sound[start..<min(start + Dictation.rate, sound.count)].map { SpeechReader.louder($0, gain).littleEndian }.withUnsafeBytes { body.append(contentsOf: $0) }
        }
        body += Data("\r\n--\(boundary)--\r\n".utf8)
        return (request, body)
    }

    static func text(in data: Data, code: Int) throws -> String {
        struct Answer: Decodable { var text: String }
        if code == 200, let answer = try? JSONDecoder().decode(Answer.self, from: data) {
            // Of our languages only Romanian has these, and with a comma.
            let comma: [Character: Character] = ["ş": "ș", "ţ": "ț", "Ş": "Ș", "Ţ": "Ț"]
            return String(answer.text.map { comma[$0] ?? $0 }).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        struct Wrong: Decodable {
            struct Detail: Decodable { var status: String? }
            var detail: Detail
        }
        // By their documentation it says so with the same number as for a wrong key.
        if code == 402 || (try? JSONDecoder().decode(Wrong.self, from: data))?.detail.status == "quota_exceeded" { throw Failure.noCredit }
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
        case .failed, nil: .notWritten
        }
    }
}
