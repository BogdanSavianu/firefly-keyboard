/// Ours, not iikb's. How likely words are that were heard, in the languages that are typed: a model for speech knows many more, and in two short
/// words it can't tell which one it hears.
public struct SpokenWords: Sendable {
    private let pairs: WordPairs
    /// How much each language counts before a word is known.
    private let usual: [Double]?
    /// A word that nobody knows, as a name, beside how much it looks like one.
    static let unknown = -4.0
    /// ln P of a word that this person uses, and the least of one that is written as a name.
    static let (own, name) = (-10.0, -16.0)
    /// Theirs, in small letters: learned words and the names of contacts.
    private let theirs: Set<String>

    public init(_ pairs: WordPairs, usual: [Double]? = nil, own: Set<String> = []) { (self.pairs, self.usual, theirs) = (pairs, usual, own) }

    /// The words of a text that say what comes next.
    public static func context(of text: String) -> [String] { WordPairs.context(of: text) }

    /// ln P(word) after others, the last one last, "" for a sentence's start and "s-" with its hyphen.
    /// - Parameter isName: it has a capital inside a sentence.
    public func likelihood(of word: String, after context: [String], isName: Bool = false) -> Double {
        let word = word.lowercased()
        let least = theirs.contains(word) ? Self.own : isName ? Self.name : -30
        if let p = pairs.next(after: Array(context.suffix(5)), usual: usual).probability(of: word), p > 0 { return max(Math.log(p), least) }
        return max(pairs.spelled(word) + Self.unknown, least)
    }
}

extension Corrector {
    /// What dictation weighs words with, nil without pairs. Words that were only typed once may be slips.
    public var spoken: SpokenWords? {
        guard let pairs else { return nil }
        let learned = memory.learnedWords.filter { memory.isKept($0.key) || memory.count(of: $0.key) > 1 }.map(\.key)
        let names = names.keys.flatMap { $0.split(separator: " ").map(String.init) }
        return SpokenWords(pairs, own: Set(learned + names))
    }
}
