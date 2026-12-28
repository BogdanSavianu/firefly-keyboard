import Foundation
import KeyboardCore

/// A language to type in. Romanian and English come with the keyboard, and the app downloads the others.
public struct KeyboardLanguage: Identifiable, Hashable, Sendable {
    public let id: String
    /// As it calls itself.
    public let name: String
    /// The letters a held key gives before its own.
    let letters: [String: String]
    /// What its addresses end with.
    let domain: String?
    public let pack: Pack?

    /// What there is to download: Tools/words/pack.py makes it and says these.
    public struct Pack: Hashable, Sendable {
        public let bytes: Int
        public let sha256: String
    }

    private init(_ id: String, _ name: String, _ letters: String, _ domain: String? = nil, _ pack: Pack? = nil) {
        (self.id, self.name, self.domain, self.pack) = (id, name, domain, pack)
        // "a ă â, i î": what a gives, and what i does.
        self.letters = Dictionary(uniqueKeysWithValues: letters.split(separator: ",").map { group in
            let parts = group.split(separator: " ", maxSplits: 1).map(String.init)
            return (parts[0], parts[1])
        })
    }

    /// More would take each other's words for slips, and it would be harder to tell which one is written.
    public static let mostAtOnce = 2
    public static let builtIn = ["ro", "en"]
    public static func named(_ id: String) -> KeyboardLanguage? { all.first { $0.id == id } }

    public static let all: [KeyboardLanguage] = [
        .init("ro", "Română", "a ă â,i î,s ș,t ț", ".ro"),
        .init("en", "English", ""),
        .init("de", "Deutsch", "a ä,o ö,u ü,s ß", ".de", LanguagePacks.all["de"]),
        .init("fr", "Français", "a à â,c ç,e é è ê ë,i î ï,o ô œ,u ù û", ".fr", LanguagePacks.all["fr"]),
        .init("es", "Español", "a á,e é,i í,n ñ,o ó,u ú ü", ".es", LanguagePacks.all["es"]),
        .init("it", "Italiano", "a à,e è é,i ì,o ò,u ù", ".it", LanguagePacks.all["it"]),
        .init("pt", "Português", "a ã á â à,c ç,e é ê,i í,o ó õ ô,u ú", ".pt", LanguagePacks.all["pt"]),
        .init("nl", "Nederlands", "e é ë,i ï,o ó ö", ".nl", LanguagePacks.all["nl"]),
        .init("pl", "Polski", "a ą,c ć,e ę,l ł,n ń,o ó,s ś,z ż ź", ".pl", LanguagePacks.all["pl"]),
        .init("sv", "Svenska", "a å ä,o ö,e é", ".se", LanguagePacks.all["sv"]),
        .init("da", "Dansk", "a æ å,o ø,e é", ".dk", LanguagePacks.all["da"]),
        .init("nb", "Norsk", "a å æ,o ø,e é", ".no", LanguagePacks.all["nb"]),
        .init("cs", "Čeština", "a á,c č,d ď,e ě é,i í,n ň,o ó,r ř,s š,t ť,u ů ú,y ý,z ž", ".cz", LanguagePacks.all["cs"]),
    ]

    /// Those among the languages of a phone and of its keyboards that we have, in their order.
    /// - Parameter names: as iOS writes them, "ro-RO" or "en_US@sw=QWERTY;hw=Automatic".
    public static func among(_ names: [String]) -> [KeyboardLanguage] {
        var seen: Set<String> = []
        return names.compactMap { name in
            let code = name.prefix { $0.isLetter }.lowercased()
            return named(code == "no" || code == "nn" ? "nb" : code)
        }.filter { seen.insert($0.id).inserted }
    }

    /// What somebody new writes in, of what needs no download: what the phone says, or English.
    public static func first(for names: [String]) -> [String] {
        let known = among(names).map(\.id).filter(builtIn.contains)
        return known.isEmpty ? ["en"] : known
    }

    /// What a held letter gives in these languages before the letter itself.
    static func first(under letter: String, in languages: [String]) -> [String] {
        var seen: Set<String> = []
        return languages.compactMap { named($0)?.letters[letter] }.flatMap { $0.split(separator: " ").map(String.init) }.filter { seen.insert($0).inserted }
    }

    /// The letters it has besides those from a to z.
    var ownLetters: [Character] { letters.values.flatMap { $0 }.filter { $0 != " " } }

    static func domains(of languages: [String]) -> [String] { languages.compactMap { named($0)?.domain } }
}

extension Settings {
    /// Whether the words that come with the keyboard are the ones that are wanted.
    public var hasBuiltInLanguages: Bool { Set(languages) == Set(KeyboardLanguage.builtIn) }
    /// The sentence model has only learned the two that come with the keyboard.
    public var hasSentenceModel: Bool { Set(languages).isSubset(of: KeyboardLanguage.builtIn) }
}

/// The words of some languages in one file: `KWPK`, the length of the lexicon as a u32, the lexicon, and the pairs. The app makes it for the languages
/// that were chosen, and the keyboard reads it where it lies. A download is such a file too, of one language.
public struct LanguageWords: Sendable {
    public let lexicon: Lexicon
    public let pairs: WordPairs

    init(lexicon: Lexicon, pairs: WordPairs) { (self.lexicon, self.pairs) = (lexicon, pairs) }

    public init?(_ data: Data, languages: [String]) {
        let data = data as NSData
        let whole = UnsafeRawBufferPointer(start: data.bytes, count: data.length)
        guard whole.count > 8, whole.prefix(4).elementsEqual("KWPK".utf8) else { return nil }
        let end = 8 + Int(UInt32(littleEndian: whole.loadUnaligned(fromByteOffset: 4, as: UInt32.self)))
        guard end < whole.count, let lexicon = Lexicon(bytes: Bytes(UnsafeRawBufferPointer(rebasing: whole[8..<end]), owner: data)),
            let pairs = WordPairs(bytes: Bytes(UnsafeRawBufferPointer(rebasing: whole[end...]), owner: data), lexicon: lexicon, languages: languages)
        else { return nil }
        (self.lexicon, self.pairs) = (lexicon, pairs)
    }

    /// The two files of the languages that come with the keyboard, in its folder.
    public init?(in folder: URL) {
        func file(_ type: String) -> Bytes? {
            guard let data = try? NSData(contentsOf: folder.appending(path: "words." + type), options: .alwaysMapped) else { return nil }
            return Bytes(UnsafeRawBufferPointer(start: data.bytes, count: data.length), owner: data)
        }
        guard let lexicon = file("lexicon").flatMap({ Lexicon(bytes: $0) }),
            let pairs = file("pairs").flatMap({ WordPairs(bytes: $0, lexicon: lexicon, languages: KeyboardLanguage.builtIn) })
        else { return nil }
        (self.lexicon, self.pairs) = (lexicon, pairs)
    }

    public static func file(_ joined: JoinedWords) -> Data {
        var data = Data("KWPK".utf8)
        withUnsafeBytes(of: UInt32(joined.lexicon.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(contentsOf: joined.lexicon)
        data.append(contentsOf: joined.pairs)
        return data
    }

    /// Where the app puts what the keyboard reads.
    public static var folder: URL? { Shared.folder?.appending(path: "words") }

    /// What the settings ask for, nil when it is what comes with the keyboard, or when it isn't there.
    public init?(for settings: Settings, in folder: URL? = Self.folder) {
        guard !settings.hasBuiltInLanguages, let name = settings.languageFile, let url = folder?.appending(path: name),
            let data = try? Data(contentsOf: url, options: .alwaysMapped)
        else { return nil }
        self.init(data, languages: settings.languages)
    }

    public func corrector() -> Corrector { Corrector(source: lexicon, pairs: pairs) }
}
