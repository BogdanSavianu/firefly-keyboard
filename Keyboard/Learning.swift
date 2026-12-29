import KeyboardCore
import KeyboardModel
import KeyboardWords
import Foundation
import Synchronization

/// The words, and what was learned from typing them. One for the whole process: iOS makes a new controller for every field, and
/// reading everything again each time would be slow.
final class Learning {
    static let shared = Learning()

    private(set) var corrector: Corrector?
    /// The words of the chosen languages aren't there, as on a new phone before the app was opened. Those that come with the keyboard would take every
    /// word for a slip.
    private(set) var lacksWords = false
    /// What dictation listens for: the languages that were chosen, and their words.
    var expected: (languages: [String], words: SpokenWords?) { (words.languages, lacksWords ? nil : corrector?.spoken) }
    private var isLoading = false
    /// Which languages, and where their words are.
    private struct Words: Equatable {
        var languages = Settings().languages
        var file: String?
    }
    private var words = Words()
    private var waiting: [() -> Void] = []
    /// The file as it was when we last read or saved it, without what was learned: that is in the corrector.
    private var last = KeptFile<TypingMemory>.Copy(TypingMemory())
    /// How often the app has asked to forget everything.
    private var clears = 0
    private let file = Known()
    private var names: [String] = []

    /// The saved file as it was when we last read or wrote it. Used where files are written, one after another.
    private nonisolated final class Known: Sendable {
        private let date = Mutex<Date?>(nil)

        func saved() { date.withLock { $0 = Kept.memory.written } }

        /// What is there now, if somebody else has written since.
        func changed() -> KeptFile<TypingMemory>.Copy? {
            guard let now = Kept.memory.written, now != date.withLock({ $0 }), let copy = Kept.memory.copy() else { return nil }
            date.withLock { $0 = now }
            return copy
        }
    }

    /// Reads the words the first time, and what was learned whenever the app or another keyboard of ours changed it. The keys do
    /// not wait for it.
    func ready(_ then: @escaping () -> Void) {
        if corrector != nil, !isLoading {
            then()
            return refresh()
        }
        waiting.append(then)
        if !isLoading { load() }
    }

    /// Other languages were chosen in the app: their words take the place of those that are here.
    func choose(_ settings: Settings) {
        let new = Words(languages: settings.languages, file: settings.languageFile)
        guard new != words else { return }
        words = new
        // While it loads, it notices at the end that it loaded the wrong ones.
        if corrector != nil, !isLoading { load() }
    }

    private func load() {
        isLoading = true
        var settings = Settings()
        (settings.languages, settings.languageFile) = (words.languages, words.file)
        Task.detached(priority: .userInitiated) { [file, words, settings] in
            let chosen = LanguageWords(for: settings)
            let lists = chosen == nil ? WordLists() : nil
            let lacksWords = chosen == nil && !Set(settings.languages).isSubset(of: Settings().languages)
            // Read in place from the file, so its weights don't count against the keyboard's memory.
            let sentence = settings.hasSentenceModel
                ? Bundle.main.url(forResource: "sentence", withExtension: "model").flatMap(SentenceModel.init(url:)) : nil
            let copy = file.changed()
            await MainActor.run {
                if let corrector = chosen?.corrector() ?? lists?.corrector() { self.loaded(corrector, words, copy, sentence, lacksWords: lacksWords) }
            }
        }
    }

    private func loaded(_ corrector: Corrector, _ words: Words, _ copy: KeptFile<TypingMemory>.Copy?, _ sentence: SentenceModel?, lacksWords: Bool) {
        if self.corrector != nil, words != self.words {
            // Others were chosen meanwhile. The keyboard goes on with those it has.
            if let copy { use(copy) }
            return load()
        }
        // What was learned goes along to the new words.
        if let memory = self.corrector?.memory { corrector.changeMemory { $0 = memory } }
        corrector.sentence = sentence
        corrector.setNames(names)
        (self.corrector, self.lacksWords) = (corrector, lacksWords)
        if let copy { use(copy) } else { last.clears = max(last.clears, clears) }
        guard words == self.words else { return load() }
        isLoading = false
        for then in waiting { then() }
        waiting = []
    }

    /// Takes over what another keyboard of ours learned, or deletes what the app deleted.
    private func use(_ copy: KeptFile<TypingMemory>.Copy) {
        guard copy.clears >= clears else { return forget() }
        if copy.isNewer(than: last) { return adopt(copy) }
        let deleted = last.obey(copy)
        if !deleted.isEmpty { corrector?.changeMemory { memory in for part in deleted { memory.forget(part) } } }
    }

    private func adopt(_ copy: KeptFile<TypingMemory>.Copy) {
        var copy = copy
        let hasMore = corrector.map { copy.keepRefusals(of: $0.memory, since: last) } ?? false
        corrector?.changeMemory {
            $0 = copy.value
            $0.tidyRefusals()
        }
        last = copy
        last.value = TypingMemory()
        if hasMore { save(last: true) }
    }

    private func refresh() {
        Task.detached(priority: .userInitiated) { [file] in
            guard let copy = file.changed() else { return }
            await MainActor.run { self.use(copy) }
        }
    }

    func save(last isLast: Bool) {
        if isLast, corrector?.memory.isFull == true { corrector?.changeMemory { $0.makeRoom() } }
        guard let memory = corrector?.memory else { return }
        var mine = last
        mine.value = memory
        last.saves += 1
        Kept.later(last: isLast) { [file, mine] in
            var copy = mine
            if let other = file.changed(), other.clears >= copy.clears {
                // Another keyboard of ours has saved more since: that counts.
                if other.isNewer(than: copy) {
                    Task { @MainActor in self.adopt(other) }
                    return
                }
                Task { @MainActor in self.use(other) }
                copy.obey(other)
            }
            Kept.memory.write(copy)
            file.saved()
        }
    }

    /// The app asks to forget everything by counting up.
    func obey(_ settings: Settings) {
        clears = max(clears, settings.learningClears)
        if corrector != nil, last.clears < clears { forget() }
    }

    private func forget() {
        corrector?.changeMemory { $0 = TypingMemory() }
        last.clears = clears
        save(last: false)
    }

    /// Names from the contacts, and words iOS writes in a way of their own. They are asked for each time and never saved.
    func use(_ names: [String]) {
        self.names = names
        corrector?.setNames(names)
    }
}
