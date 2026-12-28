import KeyboardWords
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// A digit inside a word is most likely a letter that was missed.
struct DigitTests {
    private func board(_ field: Field, isRow: Bool) -> Board {
        var settings = plain
        (settings.showsNumberRow, settings.showsNumbersOnLetters) = (isRow, !isRow)
        let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector())
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    private func type(_ text: String, on board: Board, isRow: Bool, at time: inout Double) {
        let row = Array("qwertyuiop")
        for character in text {
            guard !isRow, let place = Array("1234567890").firstIndex(of: character) else { board.type(String(character), at: &time); continue }
            // A top letter that was pulled down.
            let key = board.frame(String(row[place]))
            board.fingers.land(1, x: key.midX, y: key.midY, at: time)
            board.fingers.move(1, x: key.midX, y: key.midY + key.height * 0.8, at: time + 0.03)
            board.fingers.lift(1, x: key.midX, y: key.midY + key.height * 0.8, at: time + 0.06)
            time += 0.4
        }
    }

    private func typed(_ text: String, isRow: Bool = true) -> String {
        let field = Field()
        var time = 0.0
        type(text, on: board(field, isRow: isRow), isRow: isRow, at: &time)
        return field.string
    }

    @Test(arguments: [
        ("cont8nue ", "continue "), ("contin8e ", "continue "), ("please cont8nue ", "please continue "), ("th8s ", "this "), ("w9rk ", "work "),
        ("tomo4row ", "tomorrow "), ("n8mber ", "number "), ("toda6y ", "today "), ("sch8mbat ", "schimbat "), ("int4ebare ", "întrebare "),
        ("mul5umesc ", "mulțumesc "), ("trebu8e ", "trebuie "), ("s9unt ", "sunt "), ("aft3rnopn ", "afternoon "),
    ], [true, false])
    func aDigitInAWordIsALetter(_ pair: (text: String, wanted: String), _ isRow: Bool) { #expect(typed(pair.text, isRow: isRow) == pair.wanted) }

    /// Also as the first or the last letter, where a number is more often meant, and with a second slip beside it.
    @Test(arguments: [
        ("8mportant ", "important "), ("5omorrow ", "tomorrow "), ("yesterda6 ", "yesterday "), ("8nteresant ", "interesant "), ("3xemplu ", "exemplu "),
        ("8mpirtant ", "important "), ("th8nk 8mportant ", "think important "), ("5oday8s ", "5oday8s "), ("2saptamani ", "2 săptămâni "), ("0roblema ", "problema "),
    ], [true, false])
    func aDigitAtAnEndIsALetterToo(_ pair: (text: String, wanted: String), _ isRow: Bool) { #expect(typed(pair.text, isRow: isRow) == pair.wanted) }

    @Test(arguments: [
        "4ever", "2night", "2morrow", "5minute", "5minutes", "3persoane", "7eleven", "8ball", "10minute", "1password", "2factor",
        "4sezoane", "7zile", "2camere", "3bedroom", "4wheels", "1million", "iphone7", "windows7", "galaxy5", "nokia3", "redmi9", "xperia5", "formula1", "covid9", "playstation5",
        "etajul2", "grupa3", "scara2", "blocul4", "camera7", "version2", "chapter3", "sectorul6", "sector6", "test123", "user1234", "parola1", "password1",
    ])
    func aWordWithANumberStays(_ text: String) { #expect(typed(text + " ") == text + " ") }

    @Test(arguments: [
        "2026", "8", "1500", "b2b", "h2o", "mp3", "covid19", "l8ter", "sk8er", "gr8t", "gr8", "web3js", "log4j", "word2vec", "s24", "x86asm", "f1lm", "user4name",
        "room2b", "win7pro", "c3po", "abc4def", "utf8mb", "p2pool", "B2Bs", "SW4RT", "iPad4mini", "qwe3rty", "m4a", "i18n", "k8s", "part2of",
        "ap1a", "ap2a", "ap9a", "et3c", "a4le", "bl4a", "gpt4o",
    ])
    func codesAndNumbersStay(_ text: String) {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        field.insert(String(text.dropLast()))
        // Pasted but for its last character: with capitals, and with no taps.
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.type(text.suffix(1).lowercased() + " ", at: &time)
        #expect(field.string.lowercased() == text.lowercased() + " ")
        if text == text.lowercased() { #expect(typed(text + " ") == text + " ") }
    }

    /// In the gap under a digit a tap means the letter below it, also where no known word goes on that way ("poziti" is "poziți"). In the middle
    /// of the digit it is the digit.
    @Test(arguments: [("poziti", "3", "e"), ("cont", "8", "i"), ("est", "3", "e"), ("proprietat", "8", "i")])
    func aLowTapOnADigitIsTheLetterBelow(_ word: String, _ digit: String, _ letter: String) {
        for (isLow, wanted) in [(true, letter), (false, digit)] {
            let field = Field()
            var time = 0.0
            let board = board(field, isRow: true)
            board.type(word, at: &time)
            let key = board.frame(digit)
            board.fingers.land(1, x: key.midX, y: isLow ? key.y + key.height : key.midY, at: time)
            board.fingers.lift(1, x: key.midX, y: isLow ? key.y + key.height : key.midY, at: time + 0.05)
            #expect(field.string == word + wanted)
        }
    }

    @Test func deleteBringsTheDigitBack() {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        board.type("cont8nue ", at: &time)
        #expect(field.string == "continue ")
        board.tap("delete", at: &time)
        #expect(field.string == "cont8nue ")
        board.type("it ", at: &time)
        #expect(field.string == "cont8nue it ")
    }

    /// The digit was far from its letter: that says nothing of where the letter is tapped.
    @Test func aDigitTeachesNoBorder() throws {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        for _ in 0..<10 { board.type("cont8nue ", at: &time) }
        let learned = try #require(board.engine.corrector).memory.touches.recent.values
        #expect(learned.contains { $0["c"]?.isEmpty == false } && learned.allSatisfy { ($0["i"] ?? []).isEmpty })
    }

    /// Space after a comma, hit a little high: "heart,!Kimberly".
    @Test(arguments: [",", "?", ".", "!"], ["!", "?", ","]) func aSpaceAfterASignMayLandHigh(_ sign: String, _ above: String) {
        func after(deleting: Bool = false, _ share: Double) -> String {
            let field = Field(), board = board(field, isRow: false)
            var time = 0.0
            func tap(_ x: Double, _ y: Double) {
                board.fingers.land(1, x: x, y: y, at: time)
                board.fingers.lift(1, x: x, y: y, at: time + 0.05)
                time += 0.4
            }
            func press(_ action: KeyAction) {
                guard let frame = board.grid.rows.joined().first(where: { $0.key.action == action })?.frame else { return }
                tap(frame.midX, frame.midY)
            }
            for letter in "heart" { board.type(String(letter), at: &time) }
            press(.layer(.numbers))
            press(.character(sign))
            if deleting {
                press(.character(sign))
                press(.delete)
            }
            let key = board.frame(above)
            tap(key.midX, key.y + key.height * share)
            return field.string
        }
        #expect(after(0.97) == "heart" + sign + (above == sign ? above : " "))
        // From its middle the key is the key, and so it is for whoever is changing signs.
        #expect(after(0.7) == "heart" + sign + above)
        #expect(after(deleting: true, 0.97) == "heart" + sign + above)
    }

    /// Taps one after another in delete's row, so many key widths from delete's left edge.
    private func text(_ typed: String, thenTapping places: [Double]) -> String {
        let field = Field(), board = board(field, isRow: false)
        var time = 0.0
        for character in typed { board.type(String(character), at: &time) }
        let key = board.frame("delete"), width = board.frame("m").width
        for place in places {
            board.fingers.land(1, x: key.x + width * place, y: key.midY, at: time)
            board.fingers.lift(1, x: key.x + width * place, y: key.midY, at: time + 0.05)
            time += 0.4
        }
        return field.string
    }

    /// Whoever sees delete and taps it means it, wherever on it.
    @Test(arguments: ["so", "su", "ca ", "of ", "a", "proble", "sum", "xq"]) func deleteDeletes(_ typed: String) {
        for place in [0.02, 0.1, 0.3, 0.75, 1.4] { #expect(text(typed, thenTapping: [place]) == String(typed.dropLast()), "at \(place)") }
    }

    /// Who reaches for delete and lands short writes an "m" once, not again and again.
    @Test func aTapThatFellShortOfDeleteIsNoLetterTwice() {
        let short = -0.2
        #expect(text("casa", thenTapping: [short]) == "casam")
        #expect(text("casa", thenTapping: [short, short]) == "casa")
        #expect(text("casa", thenTapping: [short, short, short, short]) == "ca")
        // One of several, where no "m" is likely.
        #expect(text("brad", thenTapping: [0.75, 0.75, short]) == "b")
        // In the middle of the "m" it is one, and so is another where words have two.
        #expect(text("casa", thenTapping: [0.75, -0.55]) == "casm")
        #expect(text("su", thenTapping: [-0.4, -0.4]) == "summ")
        #expect(text("co", thenTapping: [short, short]) == "comm")
    }

    @Test func deleteHeldOnItsEdgeDeletes() {
        let field = Field(), board = board(field, isRow: false)
        var time = 0.0
        for character in "maybe so" { board.type(String(character), at: &time) }
        let key = board.frame("delete")
        board.fingers.land(1, x: key.x + key.width * 0.03, y: key.midY, at: time)
        #expect(field.string == "maybe s")
        for _ in 0..<2 {
            time = board.fingers.deadline ?? .nan
            board.fingers.tick(time)
        }
        board.fingers.lift(1, x: key.x + key.width * 0.03, y: key.midY, at: time + 0.01)
        #expect(field.string == "maybe")
        #expect(board.fingers.isIdle)
    }
}
