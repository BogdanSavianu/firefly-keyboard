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
        /// That didn't work. What was said is still there, for another try.
        case waiting(Problem)

        public var isOn: Bool { self != .off }
        public var isSpeaking: Bool { self == .opening || self == .listening }
        /// Nothing goes on until somebody taps.
        public var isWaiting: Bool { if case .waiting = self { true } else { false } }
        /// More of the sound may come.
        fileprivate var hears: Bool { isSpeaking || self == .closing }
    }

    public enum Problem: String, Equatable, Sendable, CaseIterable {
        case noAccess, noModel, noMicrophone, noMemory, nothingHeard, notWritten
        /// Of a service in the cloud.
        case noKey, wrongKey, noCredit, offline

        /// Where the words are, for a moment.
        public var title: String {
            switch self {
            case .noAccess: "Dictation needs Full Access"
            case .noModel: "Set up dictation in the app"
            case .noMicrophone: "Allow the microphone in the app"
            case .noMemory: "Not enough memory now"
            case .nothingHeard: "Nothing heard"
            case .notWritten: "That didn’t work"
            case .noKey: "Add your key in the app"
            case .wrongKey: "ElevenLabs refused your key"
            case .noCredit: "No ElevenLabs credit left"
            case .offline: "No connection"
            }
        }

        /// Stays until somebody does something about it.
        var lasts: Bool { self == .wrongKey || self == .noCredit }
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
        case notRead(Problem, round: Int)
        /// The service didn't write it, and the phone does.
        case helped(Problem, round: Int)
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
        /// The words are there already. Only the field they would go to now is missing.
        case confirm(String, round: Int)
        case write(String)
        case tell(Problem)
    }

    private enum Model { case none, opening, open }

    public private(set) var stage = Stage.off
    public private(set) var round = 0
    private var field: UUID?
    private var sound: [Int16] = [] { didSet { if !sound.isEmpty || stage == .opening { seconds = Double(sound.count) / Double(Self.rate) } } }
    /// Of what was said.
    public private(set) var seconds = 0.0
    private var loudest: Int16 = 0
    private var pause = Pause()
    private var model = Model.none
    private var isReading = false
    /// What was said is read already in the first short silence, and is there when it turns out to be the last.
    private enum Ahead: Equatable { case none, reading, done(String), failed }
    private var ahead = Ahead.none
    /// It goes to a service that is paid by the minute.
    public var isPaid = false
    /// Said after the words that the phone wrote in its place.
    private var problem: Problem?
    /// iOS was short of memory while the words were written.
    private var mustGo = false

    /// Of the sound, a second.
    public static let rate = 16_000
    /// A fifth of a second is no word, and what is quieter than this is no voice.
    private static let (shortest, quietest) = (rate / 5, Int16(100))
    /// More would be read again after every breath, and paid again.
    private static let (mostAhead, mostPaid) = (30 * rate, 10 * rate)
    /// It takes 10 MB, and nobody finds a mistake in more.
    public static let longest = 300 * rate

    public init() {}

    public var hasModel: Bool { model != .none }

    public mutating func take(_ event: Event) -> [Effect] {
        switch event {
        case .began(let field, let problem):
            guard stage == .off else { return [] }
            if let problem { return [.tell(problem)] }
            // Nobody could tell later whether it is still the same one.
            guard field != nil else { return [.tell(.notWritten)] }
            round += 1
            (stage, self.field, sound, loudest, pause, ahead, mustGo, self.problem) = (.opening, field, [], 0, Pause(), .none, false, nil)
            // While one speaks, so that the words are there sooner.
            return [.openMicrophone(round: round)] + openModel()

        case .microphoneOpened(let round):
            guard round == self.round, stage == .opening else { return [] }
            stage = .listening
            return []

        case .microphoneFailed(let round):
            guard round == self.round, stage.hears else { return [] }
            // Whatever went wrong there, the next time begins anew. What was said until then is written.
            if hasVoice { return [.dropMicrophone] + write() }
            let isNew = stage == .opening
            _ = stop()
            return [.dropMicrophone, .tell(isNew ? .noMicrophone : .notWritten)]

        case .heard(let part, let round):
            guard round == self.round, stage.hears else { return [] }
            if stage == .opening { stage = .listening }
            sound += part.prefix(Self.longest - sound.count)
            loudest = max(loudest, part.lazy.map { $0 == .min ? .max : abs($0) }.max() ?? 0)
            return stage == .listening && sound.count >= Self.longest ? take(.finished) : []

        case .voice(let chances, let round):
            guard round == self.round, stage == .listening else { return [] }
            pause.hear(chances)
            if pause.isOver { return end() }
            let isSilent = pause.lasts(isPaid ? Pause.shortInCloud : Pause.short)
            if isSilent, ahead == .none, model == .open, sound.count <= (isPaid ? Self.mostPaid : Self.mostAhead) {
                ahead = .reading
                return [.read(sound, round: round)]
            }
            return isSilent ? [] : forgetAhead()

        case .finished:
            switch stage {
            // Nothing was said yet.
            case .opening: return stop()
            case .listening:
                // Nobody knows yet whether there is one more word in the last of the sound.
                stage = .closing
                return forgetAhead() + [.closeMicrophone(round: round)]
            // Once more.
            case .waiting: return write()
            default: return []
            }

        case .microphoneClosed(let round):
            guard round == self.round, stage.hears else { return [] }
            return hasVoice ? write() : stop() + [.tell(.nothingHeard)]

        case .modelOpened:
            guard model == .opening else { return [] }
            model = .open
            return stage == .writing ? read() : []

        case .modelFailed:
            guard model == .opening else { return [] }
            model = .none
            // While one speaks it is opened again at the end.
            return stage == .writing ? wait(.notWritten) : []

        case .read(let text, let round, let field):
            guard round == self.round else { return [] }
            guard isReading else {
                // One that failed or found nothing is read again at the end.
                if ahead == .reading { ahead = text.flatMap { $0.isEmpty ? nil : .done($0) } ?? .failed }
                return []
            }
            let text = field == self.field ? text : nil
            (isReading, stage, sound) = (false, .off, [])
            let end: [Effect] = text.map { $0.isEmpty ? [.tell(.nothingHeard)] : [.write($0)] + (problem.map { [.tell($0)] } ?? []) } ?? [.tell(.notWritten)]
            return end + (mustGo ? dropModel() : [])

        case .notRead(let problem, let round):
            guard round == self.round else { return [] }
            guard isReading else {
                if ahead == .reading { ahead = .failed }
                return []
            }
            isReading = false
            return wait(problem)

        case .helped(let problem, let round):
            if round == self.round, problem.lasts { self.problem = problem }
            return []

        case .cancelled: return stop()

        case .field(let field, let isPrivate):
            // None may be one that is just changing. Where the words go is looked at again before they are written.
            return stage.isOn && (isPrivate || field != nil && field != self.field) ? stop() : []

        case .left: return stop() + [.dropMicrophone] + dropModel()

        case .warned:
            // Without it what was said would be lost, and it is needed only a moment longer.
            mustGo = stage == .writing
            // What reads ahead would keep it, and the sound is still there.
            return mustGo ? [] : (ahead == .reading ? forgetAhead() : []) + dropModel()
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

    private var hasVoice: Bool { sound.count >= Self.shortest && (pause.hasWords || loudest >= Self.quietest) }

    /// Nobody speaks any more.
    private mutating func end() -> [Effect] {
        guard ahead != .none, ahead != .failed else { return take(.finished) }
        let words: [Effect] = if case .done(let text) = ahead { [.confirm(text, round: round)] } else { [] }
        (stage, isReading, ahead) = (.writing, true, .none)
        return [.closeMicrophone(round: round)] + words
    }

    /// One spoke on.
    private mutating func forgetAhead() -> [Effect] {
        defer { ahead = .none }
        return ahead == .reading ? [.stopReading] : []
    }

    private mutating func write() -> [Effect] {
        stage = .writing
        // A warning may have taken it meanwhile.
        return forgetAhead() + (model == .open ? read() : openModel())
    }

    private mutating func read() -> [Effect] {
        isReading = true
        return [.read(sound, round: round)]
    }

    private mutating func wait(_ problem: Problem) -> [Effect] {
        stage = .waiting(problem)
        return mustGo ? dropModel() : []
    }

    /// Nothing is written.
    private mutating func stop() -> [Effect] {
        guard stage.isOn else { return [] }
        let (before, wasReading) = (stage, isReading || ahead == .reading)
        (stage, isReading, ahead, sound, field) = (.off, false, .none, [], nil)
        return (before.hears ? [.closeMicrophone(round: round)] : []) + (wasReading ? [.stopReading] : []) + (mustGo ? dropModel() : [])
    }
}
