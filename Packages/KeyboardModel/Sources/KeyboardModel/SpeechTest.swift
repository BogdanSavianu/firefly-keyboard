import Foundation

/// The test of dictation on the phone, only in test builds: the app downloads the model and shows the runs, the keyboard listens and writes.
/// A run is numbers only, never sound or words.
public struct SpeechTest: Codable, Equatable, Sendable, Identifiable {
    /// How far it came. The last one before iOS ended the keyboard stays.
    public enum Stage: String, Codable, Sendable { case starting, listening, waitingForModel, writing, done, stopped }

    public var began = Date()
    public var stage = Stage.starting
    public var microphone: Double?
    public var seconds = 0.0
    public var loudest = 0.0
    /// Nil until the model is there. It is there at once when it was kept from the run before.
    public var load: Double?
    public var isLoading = false
    public var writing: Double?
    public var words: Int?
    public var before = 0.0
    public var most = 0.0
    public var leastLeft = 0.0
    public var warnings = 0
    public var problem: String?

    public var id: Date { began }
    public init() {}

    /// The app puts it there in one move once every part was checked, so being there means being whole.
    public static var model: URL? { Shared.folder?.appending(path: "speech", directoryHint: .isDirectory) }
    public static var hasModel: Bool { model.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    public static var isOn: SavedFile<Bool> { SavedFile("speech-test-on.json", in: Shared.folder) }
    public static var runs: SavedFile<[SpeechTest]> { SavedFile("speech-test.json", in: Shared.folder, staysHere: true) }

    /// Puts this run at the end, or in place of what was known of it.
    public func keep() {
        var all = Self.runs.read() ?? []
        if let at = all.firstIndex(where: { $0.began == began }) { all[at] = self } else { all.append(self) }
        Self.runs.write(all.suffix(100))
    }
}
