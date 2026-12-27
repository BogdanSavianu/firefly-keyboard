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
    var write: (String) -> Void = { _ in }
    /// The languages that were chosen, and their words.
    var expected: () -> (languages: [String], words: SpokenWords?) = { ([], nil) }

    private weak var keyboard: KeyboardView?
    private let microphone = Microphone()
    private var dictation = Dictation()
    private var reader: SpeechReader?
    /// The one that was used last. iOS may not say that its keyboard went, and two microphones or models at once would be too much.
    private static weak var current: Dictator?
    /// One for the whole process.
    private static var loading: Task<SpeechReader, any Error>?
    /// Opened beside the keys, once.
    private var detector: Task<VoiceDetector?, Never>?
    private var detecting: Task<Void, Never>?
    private var reading: Task<Void, Never>?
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
        take(.began(field: field(), problem: problem))
    }
    func fieldChanged(isPrivate: Bool) { if dictation.stage.isOn { take(.field(field(), isPrivate: isPrivate)) } }
    /// The microphone and the model go with the keyboard.
    func leave() {
        take(.left)
        detector = nil
    }
    func warned() { take(.warned) }

    private var problem: Dictation.Problem? {
        if !hasAccess() { return .noAccess }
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
            (reader, asked) = (nil, asked + 1)
        case .read(let sound, let round): read(sound, round)
        case .stopReading:
            reading?.cancel()
            reading = nil
        case .confirm(let text, let round): take(.read(text, round: round, field: field()))
        case .write(let text): write(text)
        case .tell(let problem):
            health.problems += 1
            keyboard?.tell(problem)
        }
    }

    // MARK: The model

    /// Counts how often it was asked for: one that comes too late is let go.
    private var asked = 0

    private func load() {
        guard let folder = SpeechModel.folder else { return take(.modelFailed) }
        asked += 1
        let (start, before, number) = (CACurrentMediaTime(), Self.loading, asked)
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
        Task { [weak self] in
            let result = await task.result
            if Self.loading == task { Self.loading = nil }
            guard let self, asked == number else { return }
            if case .success(let new) = result {
                reader = new
                health.model = max(health.model, CACurrentMediaTime() - start)
                take(.modelOpened)
            } else {
                take(.modelFailed)
            }
        }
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
        guard let reader else { return take(.read(nil, round: round, field: nil)) }
        let start = CACurrentMediaTime()
        let (languages, words) = expected()
        reading = Task { [weak self, detector] in
            let expected = SpeechReader.Expected(languages: languages, words: words, voices: Self.speech)
            let text = try? await reader.words(in: sound, expected: expected, detector: detector?.value)
            guard !Task.isCancelled, let self else { return }
            health.writing = CACurrentMediaTime() - start
            reading = nil
            take(.read(text, round: round, field: field()))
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
        look()
        HealthKeeper.shared.spoke(health)
        resting = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.rest)) != nil, let self, !dictation.stage.isOn else { return }
            take(.warned)
            detector = nil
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
