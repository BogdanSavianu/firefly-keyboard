import Foundation
@testable import KeyboardCore
@testable import KeyboardModel
import KeyboardWords

/// The words of a correction log that somebody sent, typed again with their own taps, on the keyboard as it is now. Which of the wrong
/// corrections are still made? The log has only words that were changed, and of a sentence only the word before, so this says nothing
/// about the words that were left alone. The file is private: give its path, and never put anything of it in the repository.
///
///     Tools/bench replay corrections.json [all]
enum Replay {
    struct Word {
        var entry: CorrectionLog.Entry
        var wanted: String
        var was: String
    }

    /// Each word once: a correction that was taken back or changed later is in the log twice.
    static func words(_ entries: [CorrectionLog.Entry]) -> [Word] {
        var words: [Word] = []
        for entry in entries {
            let word = entry.word
            switch word.kind {
            case .corrected, .picked, .revised: words.append(Word(entry: entry, wanted: word.became, was: word.kind == .picked ? word.typed : word.became))
            case .takenBack, .byHand:
                let ours = word.kind == .takenBack ? word.became : word.instead ?? word.typed
                let place = words.lastIndex { $0.entry.word.typed == word.typed && $0.was == ours && entry.date.timeIntervalSince($0.entry.date) < 600 }
                let wanted = word.kind == .takenBack ? word.typed : word.became
                if let place {
                    words[place].wanted = wanted
                    words[place].entry.word.kind = word.kind
                    if words[place].entry.word.taps.isEmpty { words[place].entry.word.taps = word.taps }
                } else {
                    words.append(Word(entry: entry, wanted: wanted, was: ours))
                }
            }
        }
        return words
    }

    static func run(_ path: String, listsAll: Bool) throws {
        let log = try JSONDecoder().decode(CorrectionLog.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let all = words(log.entries)
        let words = all.filter { $0.entry.word.taps.count == $0.entry.word.typed.count && !$0.entry.word.taps.isEmpty && $0.entry.keys.contains("folded") }
        print("\(log.entries.count) entries, \(all.count) words, \(words.count) of them with their taps, on the closed phone")
        let corrector = lists.corrector()
        var typists: [Bool: Typist] = [:]
        var counts: [String: (before: Int, now: Int, of: Int)] = [:]
        for word in words {
            let hasTools = word.entry.keys.contains("tools")
            if typists[hasTools] == nil {
                typists[hasTools] = Typist(corrector, width: width)
                typists[hasTools]!.board.settings.showsTools = hasTools
            }
            let typist = typists[hasTools]!
            corrector.changeMemory { $0 = TypingMemory() }
            var last = typist
            last.clear(after: "Bine. " + (word.entry.word.before.map { $0 + " " } ?? ""))
            if last.board.engine.layer != .letters { last.type("a"); last.delete() }
            for (letter, tap) in zip(word.entry.word.typed, word.entry.word.taps) {
                if last.board.engine.shift.isUppercase != letter.isUppercase, letter.isLetter { last.shift() }
                last.board.engine.perform(.character(letter.lowercased()), in: last.field, tap: tap)
            }
            last.board.engine.perform(.space, in: last.field)
            let came = String(last.field.string.dropFirst(6 + (word.entry.word.before.map { $0.count + 1 } ?? 0)).dropLast())
            func same(_ a: String, _ b: String) -> Bool { a.lowercased().replacing("’", with: "'") == b.lowercased().replacing("’", with: "'") }
            let kind = word.entry.word.kind.rawValue
            let (isRight, wasRight) = (same(came, word.wanted), same(word.was, word.wanted))
            counts[kind, default: (0, 0, 0)].of += 1
            if wasRight { counts[kind]!.before += 1 }
            if isRight { counts[kind]!.now += 1 }
            if !isRight || listsAll {
                print("  \(kind)\t\(word.entry.word.before ?? "") | \(word.entry.word.typed) → \(came)\twas \(word.was)\twanted \(word.wanted)")
            }
        }
        for (kind, count) in counts.sorted(by: { $0.key < $1.key }) { print("\(kind): \(count.of) words, right then \(count.before), right now \(count.now)") }
    }
}
