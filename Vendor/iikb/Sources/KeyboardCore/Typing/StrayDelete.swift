/// Ours: a tap on delete that may have been meant for the letter beside it. An "m" that lands there takes the space before it away,
/// and "a mistake" becomes "aistake": two words are wrong, and what is left doesn't say which.
struct StrayDelete: Hashable {
    /// Where it landed, with the letter that is nearest.
    var tap: Tap
    /// What it took: a space or a letter, and that letter's tap.
    var taken: Character
    var takenTap: Tap?
    /// How many letters of the word stood before it afterwards.
    var place: Int
    /// The word before the space that it took, when that one was corrected: its taps are no longer those of its letters.
    var corrected: PendingWord?
}

extension Corrector {
    /// How often a tap there was meant to delete. Not `KeyMap.edgeOdds.delete`, which is for the border alone: smaller, this puts more back that was
    /// deleted on purpose.
    private static let deleteOdds = 0.04

    /// The tap that a delete was, if a letter is near enough to have been meant.
    func strayDelete(x: Double, y: Double) -> Tap? {
        guard let lexicon, pairs != nil else { return nil }
        let keys = memory.touches.layout(grid)
        return letters(lexicon).keys.compactMap { $0 }.filter { $0 != "'" && grid.reaches($0, x: x, y: y) }
            .compactMap { key in keys.logLikelihood(x: x, y: y, for: key).map { (key, $0) } }
            .max { $0.1 < $1.1 }.map { Tap(x: x, y: y, key: $0.0) }
    }

    /// What was meant if the delete was a letter: that letter is there, and what it took is back. Nil where what stands is likelier.
    /// - Parameter context: the text before the word.
    func undeleted(_ typed: TypedWord, _ stray: StrayDelete, context: String) -> String? {
        let letters = Array(typed.text)
        let taps = (before: stray.corrected?.taps ?? Array(typed.taps.prefix(stray.place)), after: Array(typed.taps.dropFirst(stray.corrected == nil ? stray.place : 0)))
        // "myName": a capital inside it says that the space was meant to go.
        guard let lexicon, letters.count == stray.place + taps.after.count, letters.count > stray.place, stray.taken != " " || stray.place > 0,
            !memory.isKept(typed.text), !zip(letters, letters.dropFirst()).contains(where: { $0.isLowercase && $1.isUppercase }),
            let frame = grid.rows.joined().first(where: { $0.key.action == .delete })?.frame
        else { return nil }
        let (before, after) = (String(letters[..<stray.place]), String(letters[stray.place...]))
        // As the keys had it.
        let first = (typed: stray.corrected?.typed ?? before, word: stray.corrected.map { Words.plain($0.word) } ?? before)
        guard first.typed.count == taps.before.count, first.word.hasSuffix(before) else { return nil }
        func score(_ words: [String], _ likelihood: Double) -> Double {
            inContext(Run(words: words, likelihood: likelihood, score: 0), typed, context) { _ in 0 }
        }
        /// Words that have the letter, there or beside it. Without it, the delete was a delete.
        func readings(_ word: TypedWord, at places: ClosedRange<Int>) -> [Candidate] {
            Array(ranked(word).lazy.filter { [memory, grid] in
                !$0.isCompletion && (lexicon.isWord($0.word) && !lexicon.isJoined($0.word) || memory.count(of: $0.word) > 1)
                    && $0.word.lowercased().enumerated().contains { places.contains($0) && (grid.key(holding: String($1)) ?? String($1)) == stray.tap.key }
            }.prefix(3))
        }
        var meant: [(words: [String], score: Double)] = []
        if stray.taken == " " {
            // The word before it was finished, and stays.
            guard let head = ranked(TypedWord(first.typed, taps: taps.before, previous: typed.previous)).first(where: { $0.word.lowercased() == first.word.lowercased() })
            else { return nil }
            let tail = TypedWord(stray.tap.key + after, taps: [stray.tap] + taps.after, previous: before.lowercased())
            let isCapitals = typed.text.count > 1 && typed.text == typed.text.uppercased()
            meant = readings(tail, at: 0...0).map {
                ([before, isCapitals ? $0.word.uppercased() : $0.word], score([before, $0.word], head.logLikelihood + $0.logLikelihood))
            }
        } else if let taken = stray.takenTap {
            let whole = TypedWord(before + String(stray.taken) + stray.tap.key + after, taps: taps.before + [taken, stray.tap] + taps.after, previous: typed.previous)
            meant = readings(whole, at: stray.place...stray.place + 2).map { ([Words.matchCase($0.word, to: typed.text[...])], score([$0.word], $0.logLikelihood)) }
        }
        guard let best = meant.max(by: { $0.score < $1.score }), best.words.allSatisfy(mayOffer) else { return nil }
        // Or somebody meant to delete, and what stands is one word.
        let whole = TypedWord(first.typed + after, taps: taps.before + taps.after, previous: typed.previous)
        guard let one = ranked(whole).lazy.filter({ !$0.isCompletion }).prefix(3).map({ score([$0.word], $0.logLikelihood) }).max() else { return nil }
        let cell = grid.cell(of: frame)
        let (u, v) = TouchModel.offset(x: stray.tap.x, y: stray.tap.y, in: cell)
        let delete = memory.touches.layout(grid).posterior("", at: frame).logPredictive(u, v) - Math.log(cell.width * cell.height) + Math.log(Self.deleteOdds)
        let margin = Self.tuning[isKnown(typed) ? "strayDeleteKnown" : "strayDelete"]
        return best.score > one + delete + margin ? best.words.joined(separator: " ") : nil
    }
}
