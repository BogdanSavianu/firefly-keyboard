import CryptoKit
import Foundation
import KeyboardWords
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// Words of one or two chosen languages.
struct LanguageTests {
    private static let lists = WordTests.lists
    private static func source(_ language: String) -> JoinedWords.Source { .init(language, in: lists.pairs)! }

    /// Taken apart and joined again they are what they were. Only likelihoods, which are rounded, may be off by one.
    @Test func joinedAgainTheyAreTheSame() {
        let start = ContinuousClock.now
        let joined = JoinedWords([Self.source("ro"), Self.source("en")])
        print("MEASURED joining two languages: \(ContinuousClock.now - start) on the Mac")
        #expect(joined.pairs.elementsEqual(Self.lists.pairs.file))
        let old = Array(Self.lists.lexicon.bytes)
        #expect(joined.lexicon.count == old.count)
        // What a branch weighs is a sum of them, in which the errors of very rare words add up.
        let off = zip(joined.lexicon, old).enumerated().filter { $1.0 != $1.1 }
            .map { (part: ($0 - Self.lists.lexicon.nodes) % 8, by: abs(Int($1.0) - Int($1.1))) }
        #expect(off.allSatisfy { $0.part == 1 && $0.by <= 1 || $0.part == 2 && $0.by <= 10 })
        #expect(off.count { $0.by > 1 } < old.count / 1000)
    }

    @Test func oneLanguageKnowsOnlyItself() throws {
        let joined = JoinedWords([Self.source("en")])
        let lexicon = try #require(Lexicon(bytes: joined.lexicon))
        let pairs = try #require(WordPairs(bytes: Bytes(joined.pairs), lexicon: lexicon, languages: ["en"]))
        #expect(lexicon.isWord("crate") && lexicon.isWord("the") && !lexicon.isWord("crește"))
        let field = Field(), board = Board(document: field, settings: plain, corrector: Corrector(source: lexicon, pairs: pairs))
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        var time = 0.0
        board.type("a crste of teh beer ", at: &time)
        #expect(field.string == "a crate of the beer ")
    }
}

/// Other words while somebody types.
struct LanguageSwitchTests {
    private static func corrector(_ language: String) throws -> Corrector {
        try #require(LanguageWords(LanguageWords.file(JoinedWords([.init(language, in: WordTests.lists.pairs)!])), languages: [language])).corrector()
    }
    private static func board(_ field: Field, _ settings: Settings = plain) throws -> Board {
        let board = Board(document: field, settings: settings, corrector: try corrector("en"))
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none))
        return board
    }

    @Test func aWordInProgressGoesOn() throws {
        let field = Field(), board = try Self.board(field)
        var time = 0.0
        board.type("the hou", at: &time)
        let before = board.engine.corrector
        board.use(try Self.corrector("en"))
        #expect(board.engine.corrector !== before)
        board.type("ae ", at: &time)
        #expect(field.string == "the house ")
    }

    @Test func withoutTheWordsNothingIsCorrected() throws {
        let field = Field(), board = try Self.board(field)
        var time = 0.0
        board.lacksWords = true
        board.type("teh ", at: &time)
        board.lacksWords = false
        board.type("adn ", at: &time)
        #expect(field.string == "teh and ")
    }

    /// German closes a quotation with the sign that English opens one with.
    @Test func anApostropheIsOneInEveryLanguage() throws {
        var settings = Settings()
        settings.languages = ["de", "en"]
        let field = Field(), board = try Self.board(field, settings)
        var time = 0.0
        board.type("dont ", at: &time)
        #expect(field.string == "don’t ")
        let german = Language.named("de")
        #expect(TypingEngine.smartQuote("'", after: "geht", in: german) == "’" && TypingEngine.smartQuote("'", after: "‚gut", in: german) == "‘")
    }
}

/// What the chosen languages change on the keys and in the files.
struct LanguageChoiceTests {
    @Test func heldLettersFollowTheLanguages() {
        #expect(Accents.held(by: "a").prefix(3) == ["ă", "â", "a"])
        #expect(Accents.held(by: "a", in: ["en"]).first == "a")
        #expect(Accents.held(by: "a", in: ["de", "ro"]).prefix(4) == ["ä", "ă", "â", "a"])
        #expect(Accents.held(by: "s", in: ["de", "en"]).prefix(2) == ["ß", "s"])
        // Every letter of every language is under a key, or the words with it could never be typed.
        for language in KeyboardLanguage.all {
            for letter in "abcdefghijklmnopqrstuvwxyz".map(String.init) {
                let first = KeyboardLanguage.first(under: letter, in: [language.id])
                let held = Accents.held(by: letter, in: [language.id])
                #expect(held.filter(first.contains) == first && Set(held).count == held.count)
            }
        }
    }

    @Test func addressesEndAsInTheCountry() {
        func dot(_ languages: [String]) -> [String] {
            KeyLayouts.layout(KeyLayoutRequest(kind: .email, languages: languages)).rows.joined().compactMap { item in
                if case .key(let key) = item, key.action == .character(".") { key.alternates } else { nil }
            }.first ?? []
        }
        #expect(dot(["ro", "en"]) == [".", ".com", ".ro"] && dot(["en"]) == [".", ".com"] && dot(["de", "ro"]) == [".", ".com", ".de", ".ro"])
    }

    @Test func aChoiceSurvivesSavingAndNonsense() throws {
        var settings = Settings()
        #expect(settings.hasBuiltInLanguages && settings.hasSentenceModel)
        (settings.languages, settings.languageFile) = (["de", "ro"], "x.words")
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: saved) == settings && !settings.hasSentenceModel)
        for (text, languages) in [(#"{"languages":[]}"#, ["ro", "en"]), (#"{"languages":["xx","en"]}"#, ["en"]), (#"{"languages":["de","fr","it"]}"#, ["de", "fr"]), (#"{"languages":7}"#, ["ro", "en"])] {
            #expect(try JSONDecoder().decode(Settings.self, from: Data(text.utf8)).languages == languages)
        }
    }

    /// The app writes them, the keyboard reads them, and a damaged file is none.
    @Test func theFileIsReadAsItWasWritten() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let data = LanguageWords.file(JoinedWords([.init("en", in: WordTests.lists.pairs)!]))
        try data.write(to: folder.appending(path: "en.words"))
        var settings = Settings()
        #expect(LanguageWords(for: settings, in: folder) == nil)
        (settings.languages, settings.languageFile) = (["en"], "en.words")
        #expect(try #require(LanguageWords(for: settings, in: folder)).lexicon.isWord("crate"))
        settings.languageFile = "gone.words"
        #expect(LanguageWords(for: settings, in: folder) == nil)
        for broken in [data.prefix(100), data.dropLast(5), Data(), Data("KWPK".utf8)] { #expect(LanguageWords(Data(broken), languages: ["en"]) == nil) }
        #expect(LanguageWords(data, languages: ["en", "de"]) == nil)
    }

    @Test func howMuchEachIsWrittenIsKept() throws {
        var memory = TypingMemory()
        #expect(memory.languageShares(of: ["ro", "en"]).map { ($0 * 100).rounded() } == [59, 41] && memory.languageShares(of: ["de"]) == [1])
        for _ in 0..<300 { memory.recordLanguage([0.9, 0.1], of: ["ro", "en"]) }
        #expect(memory.languageShares(of: ["ro", "en"])[0] > 0.8)
        // One that is new begins as the equal of the one that was written most.
        #expect(memory.languageShares(of: ["ro", "de"]) == [0.5, 0.5])
        // Saved before there was a choice.
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(TypingMemory())) as? [String: Any])
        old["languages"] = [30.0, 10.0]
        let read = try JSONDecoder().decode(TypingMemory.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(abs(read.languageShares(of: ["ro", "en"])[0] - 0.725) < 0.001)
    }
}

/// The downloads themselves, on a computer that has made them (`Tools/words/pack.py`). They are not in the repository.
struct LanguagePackTests {
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../build/packs").standardizedFileURL
    private static let areHere = LanguagePacks.all.keys.allSatisfy { FileManager.default.fileExists(atPath: folder.appending(path: $0 + ".pack").path) }

    @Test func everyLanguageCanBeHad() {
        for language in KeyboardLanguage.all { #expect((language.pack == nil) == KeyboardLanguage.builtIn.contains(language.id), "\(language.id)") }
        #expect(Set(LanguagePacks.all.keys).isSubset(of: KeyboardLanguage.all.map(\.id)))
    }

    /// What is rude in English may be said every day elsewhere, and stays offered when both are chosen.
    @Test(.enabled(if: areHere), arguments: [
        ("sv", "slut", false), ("fr", "marteau", false), ("pl", "odporny", false), ("nb", "tilbakekalle", false), ("de", "xvideos", true), ("fr", "deepthroat", true),
        ("it", "cazzo", true), ("fr", "salope", true), ("fr", "merde", true), ("es", "polla", true),
    ], ["en", "ro"])
    func whatIsRudeIsUpToTheLanguageThatHasIt(_ word: (language: String, text: String, isQuiet: Bool), beside other: String) throws {
        let data = try Data(contentsOf: Self.folder.appending(path: word.language + ".pack"))
        let own = try #require(LanguageWords((data as NSData).decompressed(using: .zlib) as Data, languages: [word.language]))
        let joined = JoinedWords([try #require(.init(word.language, in: own.pairs)), try #require(.init(other, in: WordTests.lists.pairs))])
        let lexicon = try #require(LanguageWords(LanguageWords.file(joined), languages: [word.language, other])).lexicon
        let (isWord, isQuiet) = (lexicon.isWord(word.text), lexicon.isQuiet(word.text))
        #expect(word.isQuiet ? isQuiet || !isWord : isWord && !isQuiet)
    }

    @Test(.enabled(if: areHere), arguments: [
        ("de", "ich heisse tom und wohne in einem grossen haus ", "ich heiße tom und wohne in einem großen Haus "),
        ("fr", "combien de voitures a-t-il ", "combien de voitures a-t-il "), ("fr", "c'est-a-dire que ", "c'est-à-dire que "),
        ("fr", "l'ecole ", "l'école "), ("fr", "je vais a l'hopital ", "je vais à l'hôpital "), ("fr", "etre ou ne pas etre ", "être ou ne pas être "),
        ("de", "die masse der erde ", "die Masse der Erde "), ("de", "er muss busse tun ", "er muss Buße tun "), ("da", "jeg staar i koen ", "jeg står i køen "),
        ("fr", "jai mange avec l'ecole ", "j'ai mangé avec l'école "), ("es", "manana voy a la playa ", "mañana voy a la playa "),
        ("it", "perche non vieni ", "perché non vieni "), ("pt", "voce nao sabe ", "você não sabe "), ("nl", "ik ben vandaag thuis ", "ik ben vandaag thuis "),
        ("pl", "dziekuje bardzo ", "dziękuję bardzo "), ("sv", "jag maste ga hem ", "jag måste gå hem "), ("da", "jeg vil gerne vaere med ", "jeg vil gerne være med "),
        ("nb", "jeg ma ga hjem ", "jeg må gå hjem "), ("cs", "dekuji moc ", "děkuji moc "), ("pl", "nie wiem co sie dzieje ", "nie wiem co się dzieje "), ("cs", "ja uz to mam ", "já už to mám "),
    ])
    func theDownloadIsTheOneThatIsExpected(language: String, typed: String, meant: String) throws {
        let data = try Data(contentsOf: Self.folder.appending(path: language + ".pack"))
        let pack = try #require(LanguagePacks.all[language])
        #expect(data.count == pack.bytes && SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == pack.sha256)
        let words = try #require(LanguageWords((data as NSData).decompressed(using: .zlib) as Data, languages: [language]))
        let plain = "abcdefghijklmnopqrstuvwxyz'".map(String.init), held = Set(plain + plain.flatMap { Accents.held(by: $0, in: [language]) })
        #expect(words.lexicon.letters.filter { !held.contains($0) } == [])
        var settings = KeyboardModelTests.plain
        settings.languages = [language]
        let field = Field(), board = Board(document: field, settings: settings, corrector: words.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        var time = 0.0
        board.type(typed, at: &time)
        #expect(field.string == meant)
    }

    /// "haus" is a rare name in the Romanian list.
    @Test(.enabled(if: areHere), arguments: ["ro", "en"]) func nounsKeepTheirCapitalBesideAnotherLanguage(other: String) throws {
        let data = try Data(contentsOf: Self.folder.appending(path: "de.pack"))
        let german = try #require(LanguageWords((data as NSData).decompressed(using: .zlib) as Data, languages: ["de"]))
        let joined = JoinedWords([try #require(.init("de", in: german.pairs)), try #require(.init(other, in: WordTests.lists.pairs))])
        let words = try #require(LanguageWords(LanguageWords.file(joined), languages: ["de", other]))
        #expect(["haus", "garten", "zeit"].map { words.lexicon.canonical($0) } == ["Haus", "Garten", "Zeit"])
    }
}
