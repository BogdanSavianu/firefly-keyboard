import Foundation

/// Speaking instead of typing, from the tap on the microphone until the words are written. It only decides: the keyboard has the microphone and
/// the model, does what is asked of it, and tells what came of it.
public struct Dictation: Sendable {
    public enum Stage: Equatable, Sendable {
        case off
        /// The microphone isn't there yet. The first time that takes a second or two.
        case opening
        case listening
        /// Nothing more is listened to, but the last of the sound is on its way.
        case closing
        /// The model reads the sound, or is still being opened.
        case writing

        public var isOn: Bool { self != .off }
        public var isSpeaking: Bool { self == .opening || self == .listening }
    }

    public enum Problem: String, Equatable, Sendable, CaseIterable {
        case noAccess, noModel, noMicrophone, noMemory, nothingHeard, notWritten

        /// Where the words are, for a moment.
        public var title: String {
            switch self {
            case .noAccess: "Dictation needs Full Access"
            case .noModel: "Set up dictation in the app"
            case .noMicrophone: "Allow the microphone in the app"
            case .noMemory: "Not enough memory now"
            case .nothingHeard: "Nothing heard"
            case .notWritten: "That didn’t work"
            }
        }
    }

    public enum Event: Sendable {
        /// - Parameter problem: why it can't begin.
        case began(field: UUID?, problem: Problem?)
        case finished, cancelled
        /// What comes back is of the round it was asked in: a late answer to an earlier one counts for nothing.
        case microphoneOpened(round: Int), microphoneFailed(round: Int), heard([Int16], round: Int), microphoneClosed(round: Int)
        /// How likely there was a voice in the next parts of the sound (`VoiceDetector`).
        case voice([Double], round: Int)
        case modelOpened, modelFailed
        /// - Parameter field: the one that would get the words now.
        case read(String?, round: Int, field: UUID?)
        case field(UUID?, isPrivate: Bool)
        /// The keyboard goes away.
        case left
        /// iOS is short of memory, or nobody spoke for long.
        case warned
    }

    public enum Effect: Equatable, Sendable {
        case openMicrophone(round: Int), closeMicrophone(round: Int)
        /// With all that belongs to it.
        case dropMicrophone
        case openModel, dropModel
        case read([Int16], round: Int), stopReading
        case write(String)
        case tell(Problem)
    }

    private enum Model { case none, opening, open }

    public private(set) var stage = Stage.off
    public private(set) var round = 0
    private var field: UUID?
    private var sound: [Int16] = []
    private var loudest: Int16 = 0
    private var pause = Pause()
    private var model = Model.none
    private var isReading = false
    /// iOS was short of memory while the words were written.
    private var mustGo = false

    /// Of the sound, a second.
    public static let rate = 16_000
    /// A fifth of a second is no word, and what is quieter than this is no voice.
    private static let (shortest, quietest) = (rate / 5, Int16(100))
    /// It takes 10 MB, and nobody finds a mistake in more.
    public static let longest = 300 * rate

    public init() {}

    public var seconds: Double { Double(sound.count) / Double(Self.rate) }
    public var hasModel: Bool { model != .none }

    public mutating func take(_ event: Event) -> [Effect] {
        switch event {
        case .began(let field, let problem):
            guard stage == .off else { return [] }
            if let problem { return [.tell(problem)] }
            // Nobody could tell later whether it is still the same one.
            guard field != nil else { return [.tell(.notWritten)] }
            round += 1
            (stage, self.field, sound, loudest, pause, mustGo) = (.opening, field, [], 0, Pause(), false)
            // While one speaks, so that the words are there sooner.
            return [.openMicrophone(round: round)] + openModel()

        case .microphoneOpened(let round):
            guard round == self.round, stage == .opening else { return [] }
            stage = .listening
            return []

        case .microphoneFailed(let round):
            guard round == self.round, stage.isOn, stage != .writing else { return [] }
            // Whatever went wrong there, the next time begins anew. What was said until then is written.
            if hasVoice { return [.dropMicrophone] + write() }
            let isNew = stage == .opening
            _ = stop()
            return [.dropMicrophone, .tell(isNew ? .noMicrophone : .notWritten)]

        case .heard(let part, let round):
            guard round == self.round, stage.isOn, stage != .writing else { return [] }
            if stage == .opening { stage = .listening }
            sound += part.prefix(Self.longest - sound.count)
            loudest = max(loudest, part.lazy.map { $0 == .min ? .max : abs($0) }.max() ?? 0)
            return stage == .listening && sound.count >= Self.longest ? take(.finished) : []

        case .voice(let chances, let round):
            guard round == self.round, stage == .listening else { return [] }
            pause.hear(chances)
            // As with a tap.
            return pause.isOver ? take(.finished) : []

        case .finished:
            switch stage {
            // Nothing was said yet.
            case .opening: return stop()
            case .listening:
                stage = .closing
                return [.closeMicrophone(round: round)]
            default: return []
            }

        case .microphoneClosed(let round):
            guard round == self.round, stage.isOn, stage != .writing else { return [] }
            return hasVoice ? write() : stop() + [.tell(.nothingHeard)]

        case .modelOpened:
            guard model == .opening else { return [] }
            model = .open
            return stage == .writing ? read() : []

        case .modelFailed:
            guard model == .opening else { return [] }
            model = .none
            return stage.isOn ? stop() + [.tell(.notWritten)] : []

        case .read(let text, let round, let field):
            guard round == self.round, isReading else { return [] }
            let text = field == self.field ? text : nil
            (isReading, stage) = (false, .off)
            let end: Effect = text.map { $0.isEmpty ? .tell(.nothingHeard) : .write($0) } ?? .tell(.notWritten)
            return [end] + (mustGo ? dropModel() : [])

        case .cancelled: return stop()

        case .field(let field, let isPrivate):
            // None may be one that is just changing. Where the words go is looked at again before they are written.
            return stage.isOn && (isPrivate || field != nil && field != self.field) ? stop() : []

        case .left: return stop() + [.dropMicrophone] + dropModel()

        case .warned:
            // Without it what was said would be lost, and it is needed only a moment longer.
            mustGo = stage == .writing
            return mustGo ? [] : dropModel()
        }
    }

    private mutating func openModel() -> [Effect] {
        guard model == .none else { return [] }
        model = .opening
        return [.openModel]
    }

    private mutating func dropModel() -> [Effect] {
        guard model != .none else { return [] }
        model = .none
        return [.dropModel]
    }

    private var hasVoice: Bool { sound.count >= Self.shortest && loudest >= Self.quietest }

    private mutating func write() -> [Effect] {
        stage = .writing
        // A warning may have taken it meanwhile.
        return model == .open ? read() : openModel()
    }

    private mutating func read() -> [Effect] {
        isReading = true
        defer { sound = [] }
        return [.read(sound, round: round)]
    }

    /// Nothing is written.
    private mutating func stop() -> [Effect] {
        guard stage.isOn else { return [] }
        let (before, wasReading) = (stage, isReading)
        (stage, isReading, sound, field) = (.off, false, [], nil)
        return (before == .writing ? [] : [.closeMicrophone(round: round)]) + (wasReading ? [.stopReading] : []) + (mustGo ? dropModel() : [])
    }
}
