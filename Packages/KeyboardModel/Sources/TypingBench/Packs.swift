import Foundation
@testable import KeyboardCore
@testable import KeyboardModel
import KeyboardWords

extension LanguageWords {
    /// Made as the app makes them.
    static func chosen(_ languages: [String]) -> LanguageWords {
        let words = WordLists()
        let own = LanguageWords(lexicon: words.lexicon, pairs: words.pairs)
        guard languages != KeyboardLanguage.builtIn else { return own }
        let folder = ProcessInfo.processInfo.environment["PACKS"] ?? "build/packs"
        let sources = languages.map { language in
            guard !KeyboardLanguage.builtIn.contains(language) else { return JoinedWords.Source(language, in: own.pairs)! }
            let pack = try! NSData(contentsOfFile: "\(folder)/\(language).pack").decompressed(using: .zlib) as Data
            return JoinedWords.Source(language, in: LanguageWords(pack, languages: [language])!.pairs)!
        }
        return LanguageWords(file(JoinedWords(sources)), languages: languages)!
    }
}
