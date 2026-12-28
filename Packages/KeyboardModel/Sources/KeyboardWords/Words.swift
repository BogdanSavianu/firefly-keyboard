import Foundation
import KeyboardCore

/// The words of Romanian and English, which come with the keyboard, and what usually follows what in each.
public struct WordLists: Sendable {
    public let lexicon: Lexicon
    public let pairs: WordPairs

    private static let files = Bundle.inTheKeyboard("KeyboardModel_KeyboardWords") ?? .module

    /// Read where they lie in the app, so they cost memory only for the pages that are looked at.
    public init() {
        func file(_ type: String) -> Bytes {
            // The files are part of the package: without them nothing was built.
            let url = Self.files.url(forResource: "words", withExtension: type)!
            let data = try! NSData(contentsOf: url, options: .alwaysMapped)
            return Bytes(UnsafeRawBufferPointer(start: data.bytes, count: data.length), owner: data)
        }
        lexicon = Lexicon(bytes: file("lexicon"))!
        pairs = WordPairs(bytes: file("pairs"), lexicon: lexicon)!
    }

    /// Every emoji with the words that find it, in both languages (Tools/words/emoji.py). Read when it is first asked for.
    public static let emoji = EmojiSearch(
        text: try! String(contentsOf: files.url(forResource: "emoji", withExtension: "txt")!, encoding: .utf8))

    public func corrector() -> Corrector { Corrector(source: lexicon, pairs: pairs) }
}
