import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

private func place(_ cursor: Int, in text: String) -> String.Index { text.index(text.startIndex, offsetBy: cursor) }

struct PracticeTests {
    static let lists = WordLists()

    /// Types on a real board, and tells the practice after each key what is in the field.
    private final class Trial {
        let field = Field()
        let board: Board
        var practice: Practice
        var time = 0.0

        init(_ languages: [String], _ suggests: Bool) {
            var settings = plain
            (settings.languages, settings.suggests) = (languages, suggests)
            settings.showsNumbersOnLetters = true
            board = Board(document: field, settings: settings, corrector: PracticeTests.lists.corrector())
            board.layOut(places[0])
            // As its field is: nothing is learned there.
            board.sync(InputTraits(autocapitalization: .none, isPrivate: true))
            practice = Practice(settings)
        }

        func note() { practice.changed(field.string, caret: place(field.cursor, in: field.string)) }
        func type(_ text: String) {
            for character in text {
                board.type(String(character), at: &time)
                note()
            }
        }
    }

    @Test(arguments: [["ro", "en"], ["en"], ["en", "ro"], ["de", "en"], ["ro"]], [true, false])
    func whatItAsksForWorks(languages: [String], _ suggests: Bool) throws {
        let trial = Trial(languages, suggests)
        let example = try #require(trial.practice.example)
        #expect(trial.practice.next == .correction)
        #expect(example.corrected == (languages.contains("en") ? "don't" : "să"))
        trial.type(example.text.lowercased())
        #expect(trial.practice.done.isEmpty)
        trial.type(" ")
        #expect(trial.practice.done == [.correction], "\(trial.field.string)")
        #expect(trial.field.string.lowercased() == example.text.lowercased().dropLast(example.typed.count) + example.corrected + " ")
        // The arrow above the keys, or delete where nothing is above them.
        if suggests { trial.board.undoCorrection(to: try #require(trial.board.undoable)) } else { trial.board.tap("delete", at: &trial.time) }
        trial.note()
        #expect(trial.practice.done == [.correction, .takingBack], "\(trial.field.string)")
        // The space bar, held, and the finger goes to the left.
        let (space, cursor) = (trial.board.frame("space"), trial.field.cursor)
        trial.board.fingers.land(1, x: space.midX, y: space.midY, at: trial.time)
        trial.board.fingers.tick(trial.time + 0.5)
        for step in 1...4 {
            trial.board.fingers.move(1, x: space.midX - 10 * Double(step), y: space.midY, at: trial.time + 0.5 + 0.05 * Double(step))
            trial.note()
        }
        trial.board.fingers.lift(1, x: space.midX - 40, y: space.midY, at: trial.time + 0.8)
        trial.time += 1
        #expect(trial.field.cursor == cursor - 4)
        #expect(trial.practice.next == .number)
        // Down from a letter at the top.
        let frame = trial.board.frame("i")
        trial.board.fingers.land(1, x: frame.midX, y: frame.midY, at: trial.time)
        trial.board.fingers.move(1, x: frame.midX, y: frame.midY + frame.height, at: trial.time + 0.1)
        trial.board.fingers.lift(1, x: frame.midX, y: frame.midY + frame.height, at: trial.time + 0.15)
        trial.note()
        #expect(trial.practice.next == nil, "\(trial.field.string)")
    }

    /// The keyboard takes letters away and writes others. The field may be seen in between.
    @Test func aCorrectionInSteps() {
        var settings = plain
        settings.languages = ["ro"]
        var practice = Practice(settings)
        for text in ["Vreau sa", "Vreau s", "Vreau ", "Vreau să", "Vreau să "] { practice.changed(text, caret: nil) }
        #expect(practice.done == [.correction] && !practice.offersTyped)
        practice.changed("Vreau să", caret: nil)
        #expect(practice.offersTyped)
        for text in ["Vreau să", "Vreau ", "Vreau s", "Vreau sa", "Vreau sa "] { practice.changed(text, caret: nil) }
        #expect(practice.done == [.correction, .takingBack])
    }

    /// A tap somewhere in the text is not the space bar.
    @Test func aTapInTheTextIsNoSlide() {
        var practice = Practice(plain)
        func moved(_ cursor: Int) { practice.changed("hello there", caret: place(cursor, in: "hello there")) }
        moved(11)
        moved(4)
        #expect(!practice.done.contains(.cursor))
        moved(5)
        moved(6)
        #expect(practice.done.contains(.cursor))
    }

    /// Nobody is asked for what is off.
    @Test func onlyWhatIsOn() {
        var settings = plain
        #expect(Practice(settings).parts == [.correction, .takingBack, .cursor])
        settings.showsNumbersOnLetters = true
        settings.corrects = false
        #expect(Practice(settings).parts == [.cursor, .number])
        settings.corrects = true
        settings.languages = ["de", "fr"]
        #expect(Practice(settings).parts == [.cursor, .number])
    }

    @Test func thePhoneSaysTheLanguages() {
        #expect(KeyboardLanguage.first(for: ["ro-RO", "en-US"]) == ["ro", "en"])
        #expect(KeyboardLanguage.first(for: ["en-RO", "ro_RO@sw=QWERTY-Romanian;hw=Automatic", "emoji@sw=Emoji"]) == ["en", "ro"])
        #expect(KeyboardLanguage.first(for: ["en-US"]) == ["en"])
        #expect(KeyboardLanguage.first(for: ["ja-JP"]) == ["en"])
        #expect(KeyboardLanguage.among(["de-DE", "no-NO", "en-GB", "de_AT@sw=QWERTZ"]).map(\.id) == ["de", "nb", "en"])
    }
}
