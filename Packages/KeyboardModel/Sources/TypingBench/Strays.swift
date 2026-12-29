import Foundation
@testable import KeyboardCore
import KeyboardModel
import KeyboardWords

/// An "m" that lands on delete right after a word was corrected ("vreau sa ⌫erg"): how many of the two words come out right, where delete only
/// takes the space, and where no words are shown and it brings back what was typed. Simulated, with every other letter hit. A word that needs no
/// accent gets two of its letters swapped, or it would not be corrected.
///
///     Tools/bench strays [report] [list] [en ro en-casual ro-casual]
enum Strays {
    static func run(_ names: [String], lists all: Bool) {
        for name in names.isEmpty ? ["en", "ro", "en-casual", "ro-casual"] : names {
            var pairs = 0
            var right = [true: 0, false: 0]
            for line in lines("\(name)-\(half).txt").prefix(1500) {
                let words = line.split(separator: " ").map(String.init)
                guard let at = words.indices.dropFirst().first(where: { words[$0].count > 1 && words[$0].hasPrefix("m") && words[$0 - 1].count > 1 }),
                    words[at - 1...at].allSatisfy({ $0.allSatisfy(\.isLetter) && $0 == $0.lowercased() })
                else { continue }
                let wanted = words[at - 1] + " " + words[at] + " "
                var ends: [Bool: String] = [:]
                for suggests in [true, false] {
                    var typist = Typist(lists.corrector(), width: width)
                    typist.board.settings.suggests = suggests
                    typist.clear(after: (["Bine."] + words[..<(at - 1)]).joined(separator: " ") + " ")
                    let before = typist.field.string
                    var first = Array(words[at - 1])
                    if words[at - 1].allSatisfy(\.isASCII), first.count > 3 { first.swapAt(1, 2) }
                    for letter in first + " " { typist.type(letter) }
                    // Only what was corrected, and rightly.
                    guard typist.field.string == before + words[at - 1] + " ", typist.board.undoable != nil else { break }
                    typist.strayDelete(share: Double(line.utf8.count % 10) / 40 + 0.02)
                    for letter in words[at].dropFirst() + " " { typist.type(letter) }
                    ends[suggests] = String(typist.field.string.dropFirst(before.count))
                }
                guard ends.count == 2 else { continue }
                pairs += 1
                if all, let end = ends[true], end != wanted { print("   ", wanted, "→", end) }
                for (suggests, end) in ends {
                    right[suggests]! += zip(end.split(separator: " "), wanted.split(separator: " ")).count { $0 == $1 }
                }
            }
            print(String(format: "%@: of %d words %.1f %% right, where delete brings the typed word back %.1f %%", name, 2 * pairs, 50 * Double(right[true]!) / Double(pairs), 50 * Double(right[false]!) / Double(pairs)))
        }
    }
}
