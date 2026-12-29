import Foundation
@testable import KeyboardCore
import KeyboardWords

/// Two words with no space between them: was the space missed, or is it one word that no list has ("placecards")? Counts the unknown words of the
/// sentences that would be split, and the spaces that are found when two neighbors are written together. Every letter is hit, so no tap was
/// the space. `TUNE="splitCommon=-99"` splits all as before.
///
///     Tools/bench splits [report] [list] [en ro en-casual ro-casual]
enum Splits {
    static func run(_ names: [String], lists all: Bool) {
        let corrector = lists.corrector()
        corrector.grid = Typist(corrector, width: width).board.grid
        func split(_ word: String, _ before: [String]) -> String? {
            guard word.count >= 3, word.allSatisfy(\.isLetter), word == word.lowercased() else { return nil }
            let context = (["Bine."] + before).joined(separator: " ") + " "
            let found = corrector.missedSpaces(TypedWord(word, taps: [], previous: before.last), context: context, isFinished: true)
            return found.flatMap { $0.odds >= Corrector.splitLogOdds ? $0.words : nil }
        }
        for name in names.isEmpty ? ["en", "ro", "en-casual", "ro-casual"] : names {
            var (words, joins, found) = (0, 0, 0)
            var wrong: [String] = []
            for line in lines("\(name)-\(half).txt").prefix(4000) {
                let sentence = line.split(separator: " ").map(String.init)
                for (at, word) in sentence.enumerated() {
                    words += 1
                    if let split = split(word, Array(sentence[..<at])) { wrong.append(word + " → " + split) }
                    // One pair in twenty is enough.
                    guard at > 0, words % 20 == 0, word.allSatisfy(\.isLetter), sentence[at - 1].allSatisfy(\.isLetter) else { continue }
                    joins += 1
                    let joined = (sentence[at - 1] + word).map(Typist.plain).joined()
                    if let split = split(joined, Array(sentence[..<(at - 1)])), Score.plain(split) == Score.plain(sentence[at - 1] + " " + word) { found += 1 }
                }
            }
            print(String(format: "%@: %d of %d unknown or glued words split, %.1f %% of %d missed spaces found", name, wrong.count, words, 100 * Double(found) / Double(joins), joins))
            if all { for word in wrong { print("   ", word) } }
        }
    }
}
