@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// The border between delete and the letter beside it: whoever falls short of delete, and whoever types that letter twice.
struct DeleteTests {
    static let lists = WordLists()
    private enum Kind { case letters, deletes, afterDelete }
    private typealias Count = (taps: Int, wrong: Int, twice: Int)

    /// Simulated: a thumb that lands `aim` keys to the right of the "m", or to the left of delete.
    /// - Returns: how many of its taps meant what is counted, how many did the other thing, and how many right after one that did.
    private static func type(_ words: String, aim: Double, _ kind: Kind) async -> Count {
        let words = words.split(separator: " ").map(String.init)
        let runs = await spread(16) { seed -> Count in
            var random = SplitMix(UInt64(seed) + 3)
            func normal() -> Double { (0..<12).reduce(-6.0) { sum, _ in sum + Double.random(in: 0..<1, using: &random) } }
            let field = Field(), board = Board(document: field, settings: plain, corrector: lists.corrector())
            board.ranksElsewhere = true
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            var time = 0.0
            var count = Count(0, 0, 0)
            func tap(_ key: Rect, _ off: Double) -> Int {
                let before = field.string.count, pitch = board.frame("m").width + 5
                let (x, y) = (key.midX + (off + 0.17 * normal()) * pitch, key.midY + 0.17 * key.height * normal())
                board.fingers.land(1, x: x, y: y, at: time)
                board.fingers.lift(1, x: x, y: y, at: time + 0.05)
                time += 0.2
                return field.string.count - before
            }
            for _ in 0..<40 {
                for letter in words.randomElement(using: &random)! {
                    guard kind != .deletes, letter == "m" else {
                        board.tap(String(letter), at: &time)
                        continue
                    }
                    if kind == .afterDelete {
                        board.tap("k", at: &time)
                        _ = tap(board.frame("delete"), 0.1)
                    }
                    count.taps += 1
                    if tap(board.frame("m"), aim) < 0 { count.wrong += 1 }
                }
                var wasWrong = false
                for _ in 0..<(kind == .deletes ? Int.random(in: 1...4, using: &random) : 0) {
                    let isWrong = tap(board.frame("delete"), -aim) > 0
                    count = (count.taps + 1, count.wrong + (isWrong ? 1 : 0), count.twice + (isWrong && wasWrong ? 1 : 0))
                    wasWrong = isWrong
                }
                board.tap("space", at: &time)
            }
            return count
        }
        return runs.reduce((0, 0, 0)) { ($0.0 + $1.taps, $0.1 + $1.wrong, $0.2 + $1.twice) }
    }

    private static func inThousand(_ part: Int, of all: Count) -> Double { (10_000 * Double(part) / Double(all.taps)).rounded() / 10 }

    @Test func whoFallsShortOfDeleteGetsNoLetterTwice() async {
        let words = "casa mea este foarte mare the problem is some people come home from summer camp acum vreau impreuna film maybe tomorrow"
        for (aim, most, twice) in [(0.0, 1.0, 0.0), (0.45, 22, 2), (0.6, 130, 8)] {
            let count = await Self.type(words, aim: aim, .deletes)
            let (wrong, again) = (Self.inThousand(count.wrong, of: count), Self.inThousand(count.twice, of: count))
            print("MEASURED delete, \(aim) of a key short, simulated: of 1,000 taps \(wrong) wrote a letter, \(again) twice in a row")
            #expect(wrong <= most && again <= twice)
        }
    }

    /// Of those that land on delete itself nothing can be known, and they are counted too.
    @Test func aSecondLetterStaysOne() async {
        let words = [
            "known": "comma summer immediately programming hammer commit grammar recommend community swimming common dilemma glimmer simmer",
            "rare": "grimm hamm timm klemm krumm stumm brumm mmm hmmm ummm yummm mmmm ammar zummer lemm frommer kimmel",
        ]
        for (kind, which, aim, most) in [
            (Kind.letters, "known", 0.0, 1.0), (.letters, "rare", 0, 3), (.letters, "known", 0.15, 18), (.letters, "rare", 0.15, 22),
            (.afterDelete, "rare", 0, 6), (.afterDelete, "rare", 0.15, 26),
        ] {
            let count = await Self.type(words[which]!, aim: aim, kind)
            let wrong = Self.inThousand(count.wrong, of: count)
            print("MEASURED \"m\" in \(which) words\(kind == .afterDelete ? ", right after a delete" : ""), \(aim) of a key to the right, simulated: of 1,000 \(wrong) deleted")
            #expect(wrong <= most)
        }
    }

    /// Held where it lies on the letter, it takes one letter after the other, for as long as one looks on, but not whole words.
    @Test func heldBesideDeleteItTakesNoWords() {
        for (place, isBeside) in [(-0.1, true), (0.5, false)] {
            let field = Field(), board = Board(document: field, settings: plain, corrector: Self.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            var time = 0.0
            for character in "one two three four five six seven brad" { board.type(String(character), at: &time) }
            let key = board.frame("delete"), width = board.frame("m").width
            for _ in 0..<2 { board.tap("delete", at: &time) }
            let before = field.string.count
            board.fingers.land(1, x: key.x + width * place, y: key.midY, at: time)
            #expect(field.string.count == before - 1)
            for _ in 0..<20 {
                time = board.fingers.deadline ?? .nan
                board.fingers.tick(time)
            }
            board.fingers.lift(1, x: key.x + width * place, y: key.midY, at: time + 0.01)
            #expect(isBeside ? field.string.count == before - 21 : field.string.count < before - 21)
        }
    }

    /// Delete is likely again only right after it.
    @Test func deletingEndsWithAPickOrAMove() {
        for step in ["nothing", "pick", "move"] {
            let field = Field(), board = Board(document: field, settings: plain, corrector: Self.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            var time = 0.0
            for letter in "problemm" { board.tap(String(letter), at: &time) }
            board.tap("delete", at: &time)
            #expect(board.engine.isDeleting)
            switch step {
            case "pick": board.accept(board.engine.suggestions[0])
            case "move":
                field.moveCursor(by: -3)
                board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            default: break
            }
            #expect(board.engine.isDeleting == (step == "nothing"), "\(step)")
        }
    }

    /// The key beside delete, tapped again and again until the phone is folded, is noted in keyboard health: where the taps were, and nothing else.
    @Test func tapsBesideDeleteBeforeAFoldAreNoted() {
        var noted: [Health.MissedDelete] = []
        func board(isPrivate: Bool = false) -> Board {
            let board = Board(document: Field(), settings: plain, corrector: Self.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false, isPrivate: isPrivate))
            board.missedDelete = { noted.append($0) }
            return board
        }
        var time = 0.0
        for (text, isPrivate) in [("hammer", false), ("comma", false), ("hmmm", true)] {
            let board = board(isPrivate: isPrivate)
            board.type(text, at: &time)
            board.layOut(places[3])
        }
        let deleting = board()
        deleting.type("hmm", at: &time)
        deleting.tap("delete", at: &time)
        deleting.layOut(places[3])
        #expect(noted.isEmpty)
        let stuck = board()
        stuck.type("hmmm", at: &time)
        // iOS sets the width twice. The phone wasn't folded.
        stuck.layOut(Place(width: 466, isShort: false))
        #expect(noted.isEmpty)
        stuck.layOut(places[3])
        stuck.layOut(places[0])
        #expect(noted.map(\.taps.count) == [3])
        #expect(noted[0].width == 466 && noted[0].taps.allSatisfy { abs($0 + 1.28) < 0.05 }, "\(noted[0])")
    }
}
