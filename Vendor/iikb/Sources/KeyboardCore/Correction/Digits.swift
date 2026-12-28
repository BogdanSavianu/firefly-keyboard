/// Ours: a digit inside a word was most likely meant for a letter near it: "cont8nue" is "continue". It comes from the row above the
/// letters, or from a letter that was pulled down. A digit has no place in the lexicon, so without this no other word is even looked for.
extension Corrector {
    /// The word with the letter under its digit, tapped as far to the side as the digit was, and what that is corrected to.
    /// Only for one digit between letters (`Words.hasDigitInside`): "mp3" and "covid19" stay. What it becomes has to be a common word,
    /// since people do write "l8ter" and "sk8er", and only a longer word may have another slip. At an end only in six letters or more
    /// (`Words.hasDigitAtAnEnd`), as that is where numbers belong.
    func lettersForDigit(_ word: TypedWord, context: String?, hyphened: Bool) -> String? {
        let isAtAnEnd = Words.hasDigitAtAnEnd(word.text)
        guard let lexicon, pairs != nil, isAtAnEnd || Words.hasDigitInside(word.text) else { return nil }
        var letters = Array(word.text)
        guard let at = letters.firstIndex(where: \.isNumber), let place = Array("1234567890").firstIndex(of: letters[at]) else { return nil }
        // Ten letters stand under ten digits, however the keyboard is split.
        let row = grid.rows.lazy.map { $0.compactMap(\.key.label).filter { $0.count == 1 && $0.first!.isLetter } }.first { !$0.isEmpty } ?? []
        guard row.count == 10, let key = grid.frame(of: row[place]) else { return nil }
        // "4ever", "iphone7" and "2saptamani" are a word and a number, with its accents or without.
        if isAtAnEnd {
            let rest = TypedWord(String(letters[..<at] + letters[(at + 1)...]))
            let meant = likeliestCorrection(for: rest, context: nil, guessing: true, hyphened: false)
            guard !isKnown(rest), meant.map({ isForm($0.lowercased(), of: rest.text, on: self.letters(lexicon)) }) != true else { return nil }
        }
        letters[at] = Character(row[place].lowercased())
        var read = TypedWord(String(letters), taps: word.taps, previous: word.previous)
        if read.taps.count == letters.count {
            read.taps[at] = Tap(x: min(max(read.taps[at].x, key.x), key.x + key.width), y: key.midY, key: row[place])
        }
        guard let meant = likeliestCorrection(for: read, context: context, guessing: true, hyphened: hyphened) ?? (isKnown(read) ? read.text : nil),
            !meant.contains(" ")
        else { return nil }
        // Nothing else was wrong, but for a letter beside the one under the digit, or the digit was one tap too many.
        let (hit, came) = (Array(read.text.lowercased()), Array(meant.lowercased()))
        let keys = self.letters(lexicon)
        func isAlone(_ letters: [Character]) -> Bool {
            letters.count == came.count && letters.indices.allSatisfy { $0 == at && letters.count == hit.count || keys.key(of: letters[$0]) == keys.key(of: came[$0]) }
        }
        if isAtAnEnd {
            // A number in front of a word is meant more often than one inside, so no digit is taken away, and one more letter may be wrong.
            let others = hit.indices.count { $0 != at && $0 < came.count && keys.key(of: hit[$0]) != keys.key(of: came[$0]) }
            guard hit.count == came.count, others <= (hit.count >= 7 ? 1 : 0) else { return nil }
            return languageModel(lexicon).logProbability(meant, after: nil) > Self.tuning[others == 0 ? "digitLong" : "digitShort"] ? meant : nil
        }
        // Not in a short word: "ap1a" is an apartment, not "apă".
        let isOnlySlip = isAlone(hit) || letters.count >= 5 && isAlone(Array(hit[..<at] + hit[(at + 1)...]))
        guard isOnlySlip || letters.count >= 7 else { return nil }
        let likely = languageModel(lexicon).logProbability(meant, after: nil)
        return likely > Self.tuning[letters.count >= 6 && isOnlySlip ? "digitLong" : "digitShort"] ? meant : nil
    }
}
