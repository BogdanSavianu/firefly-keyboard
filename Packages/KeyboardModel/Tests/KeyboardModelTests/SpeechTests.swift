import Foundation
import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

@Suite struct SpeechTests {
    private static let words = SpokenWords(WordLists().pairs)
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Keyboard/Speech")

    /// "Mă auzi" came out in Cyrillic.
    @Test func onlyTheLettersOfTheChosenLanguages() {
        let both = SpeechReader.Expected(languages: ["ro", "en"], words: nil, voices: nil)
        for piece in ["▁mă", "▁Ș", "ț", "Î", "▁don", "'", "?", "7", "▁"] { #expect(both.allows(piece), "\(piece)") }
        for piece in ["М", "ау", "ł", "ñ", "ü", "ß", "ş"] { #expect(!both.allows(piece), "\(piece)") }
        let others = SpeechReader.Expected(languages: ["de", "pl"], words: nil, voices: nil)
        #expect(others.allows("ü") && others.allows("ł") && !others.allows("ș"))
    }

    /// The model was sure of a letter from another language. Then no reading was left, and the keyboard would have ended.
    @Test func thereIsAlwaysAWayOn() {
        let nothing = SpeechReader.nothing
        let foreign = SpeechReader.guesses([(5, 20), (6, 8), (nothing, 2)], first: -0.001, [7], within: 9)
        #expect(foreign.map(\.token) == [nothing] && foreign[0].likely < -8)
        let usual = SpeechReader.guesses([(7, 20), (5, 19), (nothing, 18)], first: -0.4, [7], within: 9)
        #expect(usual.map(\.token) == [7, nothing] && abs(usual[1].likely + 2.4) < 1e-9)
        #expect(SpeechReader.guesses([], first: 0, [7], within: 9).map(\.token) == [nothing])
    }

    @Test func whatPeopleSayIsLikelier() {
        #expect(Self.words.likelihood(of: "auzi", after: ["", "mă"]) > Self.words.likelihood(of: "mauz", after: [""]))
        #expect(Self.words.likelihood(of: "știu", after: ["", "nu"]) > Self.words.likelihood(of: "știm", after: ["", "nu"]))
        // Somebody's own words, and what is written as a name.
        let own = SpokenWords(WordLists().pairs, own: ["krasnov"])
        #expect(own.likelihood(of: "Krasnov", after: [""]) > Self.words.likelihood(of: "Krasnov", after: [""]))
        #expect(Self.words.likelihood(of: "Krasnov", after: ["", "de"], isName: true) >= Self.words.likelihood(of: "krasnov", after: ["", "de"]))
        #expect(Self.words.likelihood(of: "Kowalczyk", after: ["", "mă"]).isFinite)
    }

    @Test(arguments: KeyboardLanguage.all.map(\.id)) func everyLanguageHasAVoice(_ id: String) throws {
        let voice = try #require(SpeechReader.Expected(languages: [id], words: nil, voices: Self.folder).voices.first)
        let seconds = Double(voice.count) / SpeechReader.rate
        #expect(seconds > 2 && seconds < 5.5 && voice.contains { abs(Int($0)) > 10_000 })
    }

    /// Somebody speaks, then the room is quiet: only the first is a voice.
    @Test func aVoiceIsToldFromNoise() async throws {
        let detector = try VoiceDetector(Self.folder.appending(path: "voice.mlmodelc"))
        let voice = try #require(SpeechReader.Expected(languages: ["ro"], words: nil, voices: Self.folder).voices.first)
        var random = SystemRandomNumberGenerator()
        let room = (0..<48_000).map { _ in Int16.random(in: -150...150, using: &random) }
        var pause = Pause()
        // As the page sends it.
        for start in stride(from: 0, to: voice.count, by: 1600) { pause.hear(try await detector.hear(Array(voice[start..<min(start + 1600, voice.count)]))) }
        #expect(pause.hasWords && !pause.isOver)
        pause.hear(try await detector.hear(room))
        #expect(pause.isOver)
        // Somebody whispers.
        await detector.begin()
        pause = Pause()
        pause.hear(try await detector.hear(voice.map { $0 / 30 }))
        #expect(pause.hasWords)
        await detector.begin()
        pause = Pause()
        pause.hear(try await detector.hear(room))
        #expect(!pause.hasWords)
    }
}
