import KeyboardCore
import KeyboardModel
import KeyboardViews
import UIKit
import os

/// Does what `Dictation` decides, with the phone's microphone and the model that the app downloaded. What was said stays in memory until it is
/// written, and is never kept.
final class Dictator {
    /// Which field this is.
    var field: () -> UUID? = { nil }
    var hasAccess: () -> Bool = { false }
    /// The words, and what was heard if they were cleaned up.
    var write: (String, String?) -> Void = { _, _ in }
    /// Who writes it, and the key for a service in the cloud.
    var service: () -> SpeechService = { .phone }
    /// Whether a language model in the cloud may clean up what it wrote.
    var cleansUp: () -> Bool = { false }
    /// The languages that were chosen, and their words.
    var expected: () -> (languages: [String], words: SpokenWords?) = { ([], nil) }

    private weak var keyboard: KeyboardView?
    private let microphone = Microphone()
    private var dictation = Dictation()
    private var reader: SpeechReader?
    /// In place of the model, when it was chosen.
    private var cloud: ElevenLabs?
    private var used = SpeechService.phone
    /// The one that was used last. iOS may not say that its keyboard went, and two microphones or models at once would be too much.
    private static weak var current: Dictator?
    /// One for the whole process.
    private static var loading: Task<SpeechReader, any Error>?
    /// Opened beside the keys, once.
    private var detector: Task<VoiceDetector?, Never>?
    private var detecting: Task<Void, Never>?
    private var reading: Task<Void, Never>?
    /// What was cleaned up last, until it is written.
    private var cleaned: (text: String, heard: String)?
    private var resting: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var health = Health.Speech()
    private var began = 0.0

    /// What opening it needs to be free, after Hex's figures on a phone, in MB.
    private static let toLoad = 60.0
    /// So long after the last time the model goes.
    private static let rest = Duration.seconds(120)

    /// - Parameter view: where the page with the microphone can be.
    func join(_ keyboard: KeyboardView, in view: UIView) {
        (self.keyboard, microphone.place) = (keyboard, view)
        microphone.tell = { [weak self] in self?.take($0) }
        microphone.reopened = { [weak self] in self?.health.reopened = (self?.health.reopened ?? 0) + 1 }
        keyboard.finishDictation = { [weak self] in self?.take(.finished) }
        keyboard.cancelDictation = { [weak self] in self?.take(.cancelled) }
    }

    /// Its keyboard is seen now: another's has gone.
    func come() { if Self.current !== self { Self.current?.leave() } }
    func begin() {
        come()
        Self.current = self
        if !dictation.stage.isOn { choose(service()) }
        take(.began(field: field(), problem: problem))
    }

    private func choose(_ wanted: SpeechService) {
        cloud = wanted == .phone ? nil : ServiceKey.read().flatMap(ElevenLabs.init)
        // Until there is a key the phone writes it.
        let service = cloud == nil && SpeechModel.isHere ? .phone : wanted
        // The model of the other one is no help.
        if service != used { take(.warned) }
        used = service
        dictation.isPaid = service != .phone
    }
    func fieldChanged(isPrivate: Bool) { if dictation.stage.isOn { take(.field(field(), isPrivate: isPrivate)) } }
    /// The microphone and the model go with the keyboard.
    func leave() {
        take(.left)
        detector = nil
        cloud = nil
    }
    func warned() { take(.warned) }

    private var problem: Dictation.Problem? {
        if !hasAccess() { return .noAccess }
        if used != .phone { return cloud == nil ? .noKey : nil }
        if !SpeechModel.isHere { return .noModel }
        return dictation.hasModel || Self.left >= Self.toLoad ? nil : .noMemory
    }

    #if targetEnvironment(simulator)
        /// The simulator hears only a tone. A sentence put beside the model, 16-bit at 16 kHz, takes its place, then silence.
        private var sentence: ArraySlice<Int16>?
        private func pretend(_ event: Dictation.Event) -> Dictation.Event {
            guard case .heard(let tone, let round) = event, let said = sentence?.prefix(tone.count) else { return event }
            sentence?.removeFirst(said.count)
            return .heard(said + [Int16](repeating: 0, count: tone.count - said.count), round: round)
        }
    #endif

    private func take(_ event: Dictation.Event) {
        #if targetEnvironment(simulator)
            let event = pretend(event)
        #endif
        let before = dictation.stage
        if case .heard(let sound, let round) = event, round == dictation.round {
            health.loudest = max(health.loudest ?? 0, Double(sound.lazy.map { $0.magnitude }.max() ?? 0) / 32768)
            keyboard?.hear(sound)
            if dictation.stage.isSpeaking { detect(in: sound, round) }
        }
        let effects = dictation.take(event)
        let now = dictation.stage
        if now != before {
            if !before.isOn { start() }
            if now == .listening { health.microphone = CACurrentMediaTime() - began }
            if now == .closing || now == .writing, before.isSpeaking { health.said = dictation.seconds }
            if now.isWaiting {
                health.problems += 1
                watching?.cancel()
                rest()
            } else if before.isWaiting, now.isOn { watch() }
            keyboard?.dictation = now
        }
        for effect in effects { act(on: effect) }
        if !now.isOn, before.isOn { end() }
    }

    private func act(on effect: Dictation.Effect) {
        switch effect {
        case .openMicrophone(let round): microphone.open(round)
        case .closeMicrophone(let round): microphone.close(round)
        case .dropMicrophone: microphone.drop()
        case .openModel: load()
        case .dropModel:
            if reader == nil { Self.loading?.cancel() }
            (reader, helper, asked) = (nil, nil, asked + 1)
        case .read(let sound, let round): read(sound, round)
        case .stopReading:
            reading?.cancel()
            reading = nil
        case .confirm(let text, let round): take(.read(text, round: round, field: field()))
        case .write(let text): write(text, cleaned?.text == text ? cleaned?.heard : nil)
        case .tell(let problem):
            health.problems += 1
            keyboard?.tell(problem)
        }
    }

    // MARK: The model

    /// Counts how often it was asked for: one that comes too late is let go.
    private var asked = 0

    private func load() {
        // There is nothing to open.
        if cloud != nil { return take(.modelOpened) }
        guard let folder = SpeechModel.folder else { return take(.modelFailed) }
        asked += 1
        Task { [weak self, asked] in
            guard let isOpen = await self?.open(folder, asked) else { return }
            self?.take(isOpen ? .modelOpened : .modelFailed)
        }
    }

    /// - Returns: whether it is there now, or nil if nobody waits for it any more.
    private func open(_ folder: URL, _ number: Int) async -> Bool? {
        guard asked == number else { return nil }
        let (start, before) = (CACurrentMediaTime(), Self.loading)
        before?.cancel()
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
        let result = await task.result
        if Self.loading == task { Self.loading = nil }
        guard asked == number else { return nil }
        guard case .success(let new) = result else { return false }
        reader = new
        health.model = max(health.model, CACurrentMediaTime() - start)
        return true
    }

    /// Opens the phone's model for the cloud's work.
    private var helper: Task<Bool?, Never>?

    /// The cloud didn't answer. What was said is written here, if the model was downloaded.
    private func help() async -> SpeechReader? {
        if let reader { return reader }
        if helper == nil, SpeechModel.isHere, Self.left >= Self.toLoad, let folder = SpeechModel.folder {
            // Goes on when one speaks on: the next try would need it too.
            asked += 1
            helper = Task { [weak self, asked] in await self?.open(folder, asked) ?? nil }
        }
        let mine = helper
        _ = await mine?.value
        if helper == mine { helper = nil }
        return reader
    }

    /// Comes with the keyboard: a voice in each language, and what tells a voice from noise.
    private static let speech = Bundle.main.url(forResource: "Speech", withExtension: nil)

    /// Whether somebody still speaks. Without the detector it ends with a tap, as before.
    private func detect(in sound: [Int16], _ round: Int) {
        guard let detector else { return }
        detecting = Task { [weak self, before = detecting] in
            // One part after another.
            await before?.value
            guard let chances = try? await detector.value?.hear(sound), !chances.isEmpty else { return }
            self?.take(.voice(chances, round: round))
        }
    }

    private func read(_ sound: [Int16], _ round: Int) {
        let (start, cloud) = (CACurrentMediaTime(), cloud)
        let (languages, words) = expected()
        reading = Task { [weak self, detector, reader] in
            var (reader, text, problem) = (reader, String?.none, Dictation.Problem.notWritten)
            if cloud != nil, let self, service() == .phone || ServiceKey.read() == nil {
                // It was allowed when one began to speak, and isn't any more.
                reader = await help()
            } else if let cloud {
                do {
                    let said = try await cloud.words(in: sound, languages: languages, detector: detector?.value)
                    let clean = self?.cleansUp() == true && !said.isEmpty ? await cloud.cleaned(said) : said
                    if clean == nil, !Task.isCancelled, let self { health.uncleaned = (health.uncleaned ?? 0) + 1 }
                    text = clean ?? said
                    if let clean, clean != said, !Task.isCancelled { self?.cleaned = (clean, said) }
                } catch {
                    problem = .init(error)
                    guard !Task.isCancelled else { return }
                    reader = await self?.help()
                    if let self, reader != nil {
                        if dictation.stage == .writing { health.fellBack = (health.fellBack ?? 0) + 1 }
                        take(.helped(problem, round: round))
                    }
                }
            }
            if text == nil, let reader {
                let expected = SpeechReader.Expected(languages: languages, words: words, voices: Self.speech)
                text = try? await reader.words(in: sound, expected: expected, detector: detector?.value)
            }
            guard !Task.isCancelled, let self else { return }
            health.writing = CACurrentMediaTime() - start
            reading = nil
            take(text.map { .read($0, round: round, field: field()) } ?? .notRead(problem, round: round))
        }
    }

    // MARK: What it takes

    private func start() {
        resting?.cancel()
        (health, began) = (Health.Speech(), CACurrentMediaTime())
        health.times = 1
        #if targetEnvironment(simulator)
            sentence = Shared.folder.flatMap { try? Data(contentsOf: $0.appending(path: "sentence.pcm")) }
                .map { $0.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }[...] }
        #endif
        if detector == nil {
            detector = Task.detached { [speech = Self.speech] in speech.flatMap { try? VoiceDetector($0.appending(path: "voice.mlmodelc")) } }
        }
        detecting = Task { [detector, before = detecting] in
            await before?.value
            await detector?.value?.begin()
        }
        watch()
    }

    private func watch() {
        resting?.cancel()
        watching?.cancel()
        watching = Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func look() { (health.mostMemory, health.leastLeft) = (max(health.mostMemory, HealthKeeper.used.megabytes), min(health.leastLeft, Self.left)) }

    private func end() {
        watching?.cancel()
        cleaned = nil
        look()
        HealthKeeper.shared.spoke(health)
        rest()
    }

    /// Later nothing stays open, but what was said and waits.
    private func rest() {
        resting?.cancel()
        resting = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.rest)) != nil, let self, !dictation.stage.isOn || dictation.stage.isWaiting else { return }
            take(.warned)
            if !dictation.stage.isOn { detector = nil }
            microphone.drop()
        }
    }

    private static var left: Double {
        #if targetEnvironment(simulator)
            1000
        #else
            Double(os_proc_available_memory()) / 1_048_576
        #endif
    }
}
