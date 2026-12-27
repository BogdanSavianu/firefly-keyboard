import Foundation
@testable import KeyboardCore
import KeyboardModel
import KeyboardWords

/// Do the borders between the keys go to where somebody taps, and do they get more words right for it?
/// Everybody types the same sentences twice: once as the keyboard is, and once without learning where the taps land. Words are learned
/// both times. After 1,000 words the grip changes: `moved` puts the whole hand elsewhere, `mirrored` has each key missed on its other side, and the
/// others are mirrored and land 0.15 of a key higher. Simulated, on the half for tuning unless it says `report`. `google` and `vertanen` are
/// people's own taps, in their order, where no grip is changed by us.
///
/// With `SPLIT=1` each half has a thumb that misses in a way of its own. There `moved` moves both alike, `each thumb` each its own way, and
/// `one thumb` only the right one. Recorded taps don't fit there: they are counted from Q, across a keyboard without a gap. G, V and space are on both halves, and everybody has their own habit which to take.
///
///     Tools/bench taps [report] [crooked] [own way] [straight] [moved] [mirrored] [google] [vertanen]
enum Taps {
    /// How many taps the drawn keys read as the letter that was meant, and how many the borders as they were just then.
    struct Hits {
        var taps = 0
        var drawn = 0
        var learned = 0
        /// Of those on G, V and space, which a split keyboard has twice.
        var (twins, twinsLearned) = (0, 0)
    }

    struct Block {
        var score = Score()
        var hits = Hits()
    }

    /// `GRIPS=48` asks only about the change of grip: that many people, who change it after 300 words, and only with learning.
    static let grips = ProcessInfo.processInfo.environment["GRIPS"].flatMap(Int.init)
    static let ends = grips == nil ? [100, 500, 1000, 1020, 1050, 1100, 1500] : [100, 300, 320, 350, 400, 600]
    static let turned = grips == nil ? 1000 : 300

    /// Everybody misses in a way of their own: each key a bit to one side, all of them low.
    static func thumbs(_ kind: String, _ seed: UInt64) -> Thumbs {
        var random = Random(state: seed)
        var thumbs = Thumbs(random: Random(state: seed + 100))
        switch kind {
        case "straight": (thumbs.drift, thumbs.others) = ([:], (0, 0))
        case "own way", "moved", "mirrored", "one thumb", "each thumb", "short":
            func hand() -> (drift: [Character: (x: Double, y: Double)], others: (x: Double, y: Double)) {
                let others = (x: random.gaussian() * 0.12, y: 0.1 + random.gaussian() * 0.12)
                return (Dictionary(uniqueKeysWithValues: "abcdefghijklmnopqrstuvwxyz".map {
                    ($0, (others.x + random.gaussian() * 0.12, others.y + random.gaussian() * 0.12))
                }), others)
            }
            (thumbs.drift, thumbs.others) = hand()
            if split {
                thumbs.right = hand()
                // Some always tap G with the same thumb, some with either.
                for key in "gv " { thumbs.rightly[key] = Double.random(in: 0...1, using: &random) }
                // Neither thumb reaches all the way to the middle.
                if kind == "short" {
                    for key: Character in ["g", "v"] {
                        thumbs.drift[key]!.x -= 0.25
                        thumbs.right!.drift[key]!.x += 0.25
                    }
                }
            }
        default: break
        }
        return thumbs
    }

    static func type(_ sentences: ArraySlice<Sentence>, _ kind: String, seed: UInt64, learns: Bool) -> [Block] {
        let corrector = lists.corrector()
        var typist = Typist(corrector, width: width, thumbs: sentences.first?.taps.isEmpty == true ? thumbs(kind, seed) : nil)
        typist.board.ranksElsewhere = true
        var blocks = ends.map { _ in Block() }
        var words = 0
        for sentence in sentences {
            guard let at = ends.firstIndex(where: { words < $0 }) else { break }
            if words >= turned, at > 0, ends[at - 1] == turned, blocks[at].score.meant == 0 { typist.thumbs?.change(kind) }
            typist.clear(after: "Bine. ")
            typist.hits = Hits()
            if !learns { corrector.changeMemory { $0.touches = TouchModel() } }
            let meant = Score.words(sentence.text)
            if sentence.taps.isEmpty { for character in sentence.text + " " { typist.type(character) } }
            for (word, taps) in zip(meant, sentence.taps) {
                let letters: [Character?] = word.count == taps.letters.count ? word.lowercased().map { $0 } : taps.letters.map { _ in nil }
                for (tap, letter) in zip(taps.letters, letters) { typist.tap(person: tap, isSpace: false, meant: letter) }
                if let space = taps.space { typist.tap(person: space, isSpace: true, meant: " ") } else { typist.type(" ") }
            }
            blocks[at].score.add(String(typist.field.string.dropFirst(6)), meant: meant, hit: nil, isExact: false)
            blocks[at].hits.taps += typist.hits.taps
            blocks[at].hits.drawn += typist.hits.drawn
            blocks[at].hits.learned += typist.hits.learned
            blocks[at].hits.twins += typist.hits.twins
            blocks[at].hits.twinsLearned += typist.hits.twinsLearned
            words += meant.count
        }
        return blocks
    }

    static func run(_ chosen: [String]) {
        let simulated = ["crooked", "own way", "straight", "moved", "mirrored"] + (split ? ["one thumb", "each thumb", "short"] : [])
        for kind in chosen.isEmpty ? simulated + (split ? [] : ["google", "vertanen"]) : chosen {
            let parts: [ArraySlice<Sentence>]
            if simulated.contains(kind) {
                let sentences = zip(lines("ro-\(half).txt"), lines("en-\(half).txt")).flatMap { [$0, $0, $1] }.map { Sentence(text: $0) }
                let each = grips == nil ? 400 : 160
                parts = (0..<(grips ?? 8)).map { sentences[($0 * each)..<(($0 + 1) * each)] }
            } else {
                parts = TypingBench.people(kind).chunked { $0.person == $1.person }
            }
            let (people, sentences) = (parts.count, parts)
            print("\(kind), \(people) people")
            nonisolated(unsafe) var sums: [Bool: [Block]] = [:]
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: grips == nil ? people * 2 : people) { place in
                let (person, learns) = grips == nil ? (place / 2, place.isMultiple(of: 2)) : (place, true)
                let blocks = type(sentences[person], kind, seed: UInt64(person) + (half == "tune" ? 7 : 1007), learns: learns)
                lock.withLock {
                    guard var sum = sums[learns] else { return sums[learns] = blocks }
                    for at in sum.indices {
                        sum[at].score.add(blocks[at].score)
                        sum[at].hits.taps += blocks[at].hits.taps
                        sum[at].hits.drawn += blocks[at].hits.drawn
                        sum[at].hits.learned += blocks[at].hits.learned
                        sum[at].hits.twins += blocks[at].hits.twins
                        sum[at].hits.twinsLearned += blocks[at].hits.twinsLearned
                    }
                    sums[learns] = sum
                }
            }
            func share(_ part: Int, _ whole: Int) -> Double { 100 * Double(part) / Double(max(whole, 1)) }
            for (at, end) in ends.enumerated() where sums[true]![at].score.meant > 0 {
                let (with, without) = (sums[true]![at], sums[false]?[at] ?? Block())
                if grips != nil {
                    print(
                        String(
                            format: "  to word %4d%@: taps on the right key %.1f %%%@, words right %.1f %% (%d)", end, end > turned ? " (new grip)" : "",
                            share(with.hits.learned, with.hits.taps),
                            with.hits.twins > 0 ? String(format: ", %.1f %% of those on both halves", share(with.hits.twinsLearned, with.hits.twins)) : "", 100 - share(with.score.wrong, with.score.meant), with.score.meant))
                    continue
                }
                print(
                    String(
                        format: "  to word %4d%@: taps on the right key %.1f %% drawn, %.1f %% without learning, %.1f %% with; words right %.1f %% without, %.1f %% with (%d)",
                        end, end > turned && simulated.contains(kind) ? " (new grip)" : "", share(with.hits.drawn, with.hits.taps), share(without.hits.learned, without.hits.taps),
                        share(with.hits.learned, with.hits.taps), 100 - share(without.score.wrong, without.score.meant),
                        100 - share(with.score.wrong, with.score.meant), with.score.meant))
            }
        }
    }
}

extension Thumbs {
    /// The other hand, or the phone held from the other side.
    mutating func turn() {
        drift = drift.mapValues { (-$0.x, $0.y - 0.15) }
        others = (-others.x, others.y - 0.15)
        right = right.map { ($0.drift.mapValues { (-$0.x, $0.y - 0.15) }, (-$0.others.x, $0.others.y - 0.15)) }
    }

    mutating func change(_ kind: String) {
        switch kind {
        case "moved": move()
        case "one thumb", "each thumb":
            let by = (x: random.gaussian() * 0.25, y: random.gaussian() * 0.25)
            if kind == "each thumb" { move(apart: true) }
            guard let hand = right else { break }
            right = (hand.drift.mapValues { ($0.x + by.x, $0.y + by.y) }, (hand.others.x + by.x, hand.others.y + by.y))
        case "mirrored":
            (drift, others) = (drift.mapValues { (-$0.x, $0.y) }, (-others.x, others.y))
            right = right.map { ($0.drift.mapValues { (-$0.x, $0.y) }, (-$0.others.x, $0.others.y)) }
        default: turn()
        }
    }

    /// The whole hand somewhere else, and each key a little on its own.
    mutating func move(apart movesApart: Bool = false) {
        let by = (x: random.gaussian() * 0.25, y: random.gaussian() * 0.25)
        others = (others.x + by.x, others.y + by.y)
        for (letter, at) in drift.sorted(by: { $0.key < $1.key }) {
            drift[letter] = (at.x + by.x + random.gaussian() * 0.06, at.y + by.y + random.gaussian() * 0.06)
        }
        guard !movesApart, let hand = right else { return }
        right = (hand.drift.mapValues { ($0.x + by.x, $0.y + by.y) }, (hand.others.x + by.x, hand.others.y + by.y))
    }
}
