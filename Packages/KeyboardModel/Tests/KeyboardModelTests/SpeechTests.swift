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
        var random = SplitMix(2)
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

    /// Room noise alone became "Thank you." and "I don't know.".
    @Test func nobodySpokeInAnEmptyRoom() async throws {
        let detector = try VoiceDetector(Self.folder.appending(path: "voice.mlmodelc"))
        let voice = try #require(SpeechReader.Expected(languages: ["ro"], words: nil, voices: Self.folder).voices.first)
        // The same rooms each time. In 8 of 1,000 it hears somebody.
        var random = SplitMix(1), heard = 0
        for _ in 0..<300 where try await detector.hasVoice(in: (0..<40_000).map { _ in Int16.random(in: -60...60, using: &random) }[...]) { heard += 1 }
        #expect(heard <= 6)
        let room = (0..<40_000).map { _ in Int16.random(in: -60...60, using: &random) }
        #expect(try await !detector.hasVoice(in: room[...]))
        #expect(try await detector.hasVoice(in: (room + voice.map { $0 / 30 } + room)[...]))
        // One word, shorter than what it looks at at a time.
        #expect(try await detector.hasVoice(in: voice[8000..<11_000]))
        #expect(try await !detector.hasVoice(in: []))
        // What is being listened to goes on as if nobody had asked.
        await detector.begin()
        let whole = try await detector.hear(voice)
        await detector.begin()
        let first = try await detector.hear(Array(voice.prefix(20_000)))
        _ = try await detector.hasVoice(in: room[...])
        #expect(try await first + detector.hear(Array(voice.dropFirst(20_000))) == whole)
    }

    /// The model reads best what is as loud as the voices before it.
    @Test func quietSoundIsTurnedUp() throws {
        func loud(_ sound: [Int16]) -> Int { sound.lazy.map { abs(Int($0)) }.max() ?? 0 }
        let voice = try #require(SpeechReader.Expected(languages: ["ro"], words: nil, voices: Self.folder).voices.first)
        let usual = SpeechReader.evened(voice[...])
        #expect(usual.count == voice.count && abs(loud(usual) - loud(voice)) < loud(voice) / 5)
        for less in [3, 30, 100] as [Int16] {
            let quiet = SpeechReader.evened(voice.map { $0 / less }[...])
            #expect(quiet.count == voice.count && abs(loud(quiet) - loud(usual)) < loud(usual) / 5)
        }
        // A knock is no voice, nothing stays nothing, and a slice begins where it begins.
        var knocked = voice.map { $0 / 30 }
        for at in 100..<160 { knocked[at] = 32_000 }
        #expect(loud(Array(SpeechReader.evened(knocked[...])[1000...])) > loud(usual) * 4 / 5)
        #expect(SpeechReader.evened([Int16](repeating: 0, count: 1000)[...]) == [Int16](repeating: 0, count: 1000))
        #expect(SpeechReader.evened(voice[20_000...]).count == voice.count - 20_000 && SpeechReader.evened([]).isEmpty)
    }
}
