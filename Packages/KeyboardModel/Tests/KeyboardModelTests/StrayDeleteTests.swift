@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// An "m" that lands on delete takes the space or the letter before it away. The word that comes of it says so.
struct StrayDeleteTests {
    static let lists = WordLists()

    /// Types on a keyboard of its own, where "<" is a tap on delete near m, "[" one in delete's middle, "{" delete held, and "^" caps lock.
    private func typed(_ text: String, corrects: Bool = true, share: Double = 0.11, smart: Bool = false) -> (field: Field, board: Board, time: Double) {
        let field = Field()
        var settings = plain
        (settings.corrects, settings.smartPunctuation) = (corrects, smart)
        let board = Board(document: field, settings: settings, corrector: Self.lists.corrector())
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: smart))
        var time = 0.0
        for character in text {
            switch character {
            case "<":
                let key = board.frame("delete")
                board.fingers.land(1, x: key.x + key.width * share, y: key.midY, at: time)
                board.fingers.lift(1, x: key.x + key.width * share, y: key.midY, at: time + 0.05)
                time += 0.4
            case "[": board.tap("delete", at: &time)
            case "{": board.hold("delete", for: 0.6, at: &time)
            case "^":
                for _ in 0..<2 {
                    board.tap("shift", at: &time)
                    time -= 0.25
                }
                time += 0.5
            case _ where character.isUppercase:
                board.tap("shift", at: &time)
                board.type(character.lowercased(), at: &time)
            default: board.type(String(character), at: &time)
            }
        }
        return (field, board, time)
    }

    @Test(arguments: [
        ("she made a <istake ", "she made a mistake ", "aistake"), ("see you on <onday ", "see you on Monday ", "ononday"),
        ("this <atter ", "this matter ", "thisatter"), ("ma duc cu <asina ", "mă duc cu mașina ", "cuasina"), ("cel <ai ", "cel mai ", "celai"),
        // It took a letter.
        ("my fa<ily ", "my family ", "fily"), ("a new co<puter ", "a new computer ", "cputer"), ("i re<ember ", "i remember ", "rember"),
        ("din ro<ania ", "din românia ", "rania"),
        // The word before it was corrected: delete took its space, and that is nobody's wish to have "teh" back.
        ("she made teh <istake ", "she made the mistake ", "theistake"), ("vreau sa <erg ", "vreau să merg ", "săerg"),
        ("nu stiu <ai ", "nu știu mai ", "știuai"), ("i dont <iss ", "i don't miss ", "don'tiss"), ("becuase <y ", "because my ", "becausey"),
    ])
    func theLetterAndWhatWasTakenComeBack(text: String, wanted: String, left: String) {
        let (field, board, _) = typed(text)
        #expect(field.string == wanted)
        #expect(board.undoable == left)
    }

    /// The apostrophe on the screen is a curled one.
    @Test func alsoAfterAnApostrophe() {
        #expect(typed("i dont <iss ", smart: true).field.string == "i don’t miss ")
    }

    /// Whoever deletes on purpose keeps what comes of it, also near the edge.
    @Test(arguments: [
        ("some <thing ", "something "), ("some [thing ", "something "), ("she went in <to ", "she went into "), ("an <other ", "another "),
        ("tj<he ", "the "), ("tj[he ", "the "), ("can <not ", "cannot "), ("ca <re ", "care "), ("goof<d ", "good "), ("goof[d ", "good "),
        // After a correction too.
        ("teh <n ", "then "), ("teh <y ", "they "), ("wiht <out ", "without "), ("sme <thing ", "something "),
        // In delete's middle.
        ("she made a [istake ", "she made aistake "),
    ])
    func whatWasDeletedStaysDeleted(text: String, wanted: String) {
        #expect(typed(text).field.string == wanted)
    }

    /// A capital inside a word was put there on purpose, and so was the word: it ends as after a delete in its middle.
    @Test(arguments: ["my <Name ", "mai <Mult ", "casa <Verde ", "Casa <Mea ", "Casa <Verde "])
    func namesThatWereJoinedGetNoLetter(text: String) {
        #expect(typed(text).field.string == typed(text.replacing("<", with: "[")).field.string)
    }

    @Test func capitalsStay() {
        #expect(typed("^she made a <istake ").field.string == "SHE MADE A MISTAKE ")
        #expect(typed("A <istake ").field.string == "A mistake ")
    }

    /// Whoever deletes a space on purpose, anywhere on delete, and goes on without a capital, hardly ever gets an "m".
    /// Also when the first of them was corrected.
    @Test(arguments: [false, true]) func joinedWordsHardlyEverGetTheLetter(_ slips: Bool) async {
        let words = "casa verde home page my name data base mare soare web site foto club auto parc super star".split(separator: " ").map(String.init)
        let pairs = words.enumerated().flatMap { place, first in words.filter { $0 != first }.map { (place: place, first: first, second: $0) } }
        let ends = await spread(pairs.count) { index -> (isMeant: Bool, end: String?) in
            var (place, first, second) = pairs[index]
            if slips {
                var letters = Array(first)
                letters.swapAt(letters.count - 2, letters.count - 1)
                first = String(letters)
                guard typed(first + " ").field.string != first + " " else { return (false, nil) }
            }
            let share = Double((place * 7 + index) % 20) / 20 + 0.025
            let end = typed("\(first) <\(second) ", share: share).field.string
            return (true, end.contains("m" + second) || end.contains(" m") && !second.hasPrefix("m") ? end : nil)
        }
        let (count, changed) = (ends.count(where: \.isMeant), ends.compactMap(\.end))
        print("MEASURED \(changed.count) of \(count) joined words\(slips ? ", the first corrected," : "") got a letter that wasn't typed: \(changed)")
        #expect(count > 100 && changed.count * 100 <= count)
    }

    /// The delete was in a word that is gone, so it says nothing about the next one.
    @Test func aPickedWordEndsIt() {
        func text(_ deletes: Bool) -> String {
            var (field, board, time) = typed(deletes ? "e <" : "e")
            board.accept(Suggestion("este", .candidate))
            for character in "oana " { board.type(String(character), at: &time) }
            return field.string
        }
        #expect(text(true) == text(false))
    }

    @Test func theWordsAreCountedOnce() {
        #expect(typed("she made a <istake ").board.takeLog().tally.words == 4)
    }

    /// The word before it stays corrected, and is no word of theirs as it was typed.
    @Test func nothingIsLearnedOfTheWordBeforeIt() {
        let board = typed("she made teh <istake today ").board
        let memory = board.engine.corrector!.memory
        #expect(!memory.isKept("teh") && memory.fixes == nil && memory.count(of: "theistake") == 0 && memory.count(of: "teh") == 0)
        // As when nothing had to be corrected before it.
        let other = typed("she made the <istake today ").board.engine.corrector!.memory
        for word in ["she", "made", "the", "mistake", "today"] { #expect(memory.count(of: word) == other.count(of: word), "\(word)") }
        #expect(board.takeLog().tally.undone == 0)
    }

    /// Two deletes in a row, or one that is held, were no letter. Nor is anything changed for somebody who corrects nothing.
    @Test func onlyOneTapMayBeALetter() {
        #expect(!typed("she made a s<<istake ").field.string.contains("a mistake"))
        #expect(!typed("she made a {istake ").field.string.contains("a mistake"))
        #expect(typed("she made a <istake ", corrects: false).field.string == "she made aistake ")
    }

    /// The word above the keys, or the button, brings back what was there.
    @Test func itIsTakenBack() {
        var (field, board, time) = typed("she made a <istake ")
        board.takeBack(at: &time)
        #expect(field.string == "she made aistake ")
        (field, board, time) = typed("she made a <istake today")
        #expect(field.string == "she made a mistake today" && board.undoable == "aistake")
        board.undoCorrection(to: "aistake")
        #expect(field.string == "she made aistake today")
    }

    /// However many there were among other corrections, taking all of them back leaves what the taps had left.
    @Test(arguments: [1, 2, 3] as [UInt64]) func allOfItComesBack(seed: UInt64) {
        var random = SplitMix(seed)
        let words = "a mistake made me some more of the same mai mult ca o masa mare cu mine teh wrok nu mai stiu".split(separator: " ").map(String.init)
        var repaired = 0
        for _ in 0..<30 {
            var (field, board, time) = typed("")
            var left = ""
            for _ in 0..<7 {
                for character in words.randomElement(using: &random)! {
                    // Right after a correction, delete takes it back.
                    if character == "m", !left.isEmpty, board.undoable == nil || left.last != " ", Bool.random(using: &random) {
                        let key = board.frame("delete")
                        board.fingers.land(1, x: key.x + key.width * 0.11, y: key.midY, at: time)
                        board.fingers.lift(1, x: key.x + key.width * 0.11, y: key.midY, at: time + 0.05)
                        time += 0.4
                        left.removeLast()
                    } else {
                        board.type(String(character), at: &time)
                        left.append(character)
                    }
                }
                board.type(" ", at: &time)
                left += " "
            }
            repaired += field.string.split(separator: " ").count > left.split(separator: " ").count ? 1 : 0
            var undone = 0
            while board.undoable != nil, undone < 20 {
                board.undoCorrection(to: board.undoable ?? "")
                undone += 1
            }
            #expect(field.string == left)
        }
        #expect(repaired > 3, "\(repaired)")
    }

    /// The bar says what the space will write.
    @Test func theBarShowsIt() throws {
        let board = typed("she made a <istake").board
        var job = try #require(board.suggestionJob())
        job.run()
        board.finish(job)
        #expect(board.suggestions.first { $0.kind == .correction }?.text == "a mistake")
        #expect(board.suggestions.count { $0.kind == .correction } == 1)
    }
}
