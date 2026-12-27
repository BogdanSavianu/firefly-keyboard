import Foundation
@testable import KeyboardCore
import Testing

@testable import KeyboardModel

@Suite struct DictationTests {
    private static let field = UUID()
    private static let voice = (0..<16_000).map { Int16(8000 * sin(Double($0) / 9)) }

    /// Does what it is told, as the keyboard does, and remembers it.
    private struct Phone {
        var dictation = Dictation()
        var written: [String] = [], told: [Dictation.Problem] = []
        var listens = false, hasModel = false, isReading = false
        var field: UUID? = DictationTests.field

        @discardableResult mutating func take(_ event: Dictation.Event) -> [Dictation.Effect] {
            // The page switched it off itself.
            if case .microphoneClosed(let round) = event, round == dictation.round { listens = false }
            let effects = dictation.take(event)
            for effect in effects {
                switch effect {
                case .openMicrophone: listens = true
                case .closeMicrophone, .dropMicrophone: listens = false
                case .openModel: hasModel = true
                case .dropModel: hasModel = false
                case .read: isReading = true
                case .stopReading: isReading = false
                case .confirm(let text, let round): take(.read(text, round: round, field: field))
                case .write(let text): written.append(text)
                case .tell(let problem): told.append(problem)
                }
            }
            return effects
        }

        mutating func speak() {
            take(.began(field: field, problem: nil))
            take(.microphoneOpened(round: dictation.round))
            take(.heard(DictationTests.voice, round: dictation.round))
        }
    }

    @Test func itEndsByItselfAfterTheLastWord() {
        var phone = Phone()
        phone.speak()
        phone.take(.modelOpened)
        let quarter = VoiceDetector.seconds
        phone.take(.voice([0.9, 0.9], round: 1))
        // A breath between two words.
        phone.take(.voice(Array(repeating: 0.02, count: Int(Pause.afterWords / quarter)), round: 1))
        #expect(phone.dictation.stage == .listening)
        phone.take(.voice([0.8], round: 1))
        phone.take(.voice(Array(repeating: 0.02, count: Int(Pause.afterWords / quarter)), round: 1))
        #expect(phone.dictation.stage == .listening && phone.listens)
        // Of an earlier round.
        phone.take(.voice([0, 0, 0], round: 0))
        #expect(phone.dictation.stage == .listening)
        #expect(phone.take(.voice([0.02, 0.02], round: 1)) == [.closeMicrophone(round: 1)])
        phone.take(.voice([0.02], round: 1))
        phone.take(.microphoneClosed(round: 1))
        phone.take(.read("Mă auzi?", round: 1, field: Self.field))
        #expect(phone.written == ["Mă auzi?"] && phone.told.isEmpty)
    }

    /// So the words are there as soon as it is clear that nothing follows.
    @Test func whatWasSaidIsReadAheadInASilence() {
        var phone = Phone()
        let short = Array(repeating: 0.0, count: 2), long = Array(repeating: 0.0, count: 7)
        phone.speak()
        phone.take(.modelOpened)
        phone.take(.voice([0.9], round: 1))
        #expect(phone.take(.voice(short, round: 1)) == [.read(Self.voice, round: 1)])
        // It was only a breath. What was read until there says nothing any more.
        phone.take(.heard(Self.voice, round: 1))
        #expect(phone.take(.voice([0.9], round: 1)) == [.stopReading])
        #expect(phone.take(.voice(short, round: 1)) == [.read(Self.voice + Self.voice, round: 1)])
        phone.take(.read("Mă auzi acum?", round: 1, field: Self.field))
        #expect(phone.written.isEmpty && phone.dictation.stage == .listening)
        phone.take(.voice(long, round: 1))
        #expect(phone.written == ["Mă auzi acum?"] && phone.dictation.stage == .off && !phone.listens && phone.dictation.seconds == 2)
        // One that takes longer is waited for.
        phone.speak()
        phone.take(.voice([0.9] + short, round: 2))
        #expect(phone.take(.voice(long, round: 2)) == [.closeMicrophone(round: 2)] && phone.dictation.stage == .writing)
        phone.take(.microphoneClosed(round: 2))
        phone.take(.read("Da.", round: 2, field: Self.field))
        #expect(phone.written.last == "Da.")
        // iOS is short of memory: the model isn't kept for it, and is opened again at the end.
        phone.speak()
        phone.take(.voice([0.9] + short, round: 3))
        #expect(phone.take(.warned) == [.stopReading, .dropModel])
        phone.take(.voice(long, round: 3))
        #expect(phone.take(.microphoneClosed(round: 3)) == [.openModel] && phone.take(.modelOpened) == [.read(Self.voice, round: 3)])
        phone.take(.read("Nu.", round: 3, field: Self.field))
        #expect(phone.written.last == "Nu.")
        // One that failed is done again.
        phone.speak()
        phone.take(.voice([0.9] + short, round: 4))
        phone.take(.read(nil, round: 4, field: Self.field))
        phone.take(.voice(long, round: 4))
        #expect(phone.take(.microphoneClosed(round: 4)) == [.read(Self.voice, round: 4)])
        phone.take(.cancelled)
        // After a tap there may be one more word in the last of the sound.
        phone.speak()
        phone.take(.voice([0.9] + short, round: 5))
        phone.take(.read("Da.", round: 5, field: Self.field))
        phone.take(.finished)
        #expect(phone.take(.microphoneClosed(round: 5)) == [.read(Self.voice, round: 5)])
        // The words keep to their field.
        phone.take(.cancelled)
        phone.speak()
        phone.take(.voice([0.9] + short, round: 6))
        phone.take(.read("Da.", round: 6, field: Self.field))
        phone.field = UUID()
        phone.take(.voice(long, round: 6))
        #expect(phone.written.count == 3 && phone.told == [.notWritten])
    }

    /// A service in the cloud says why it can't. Read ahead it only failed once, and is asked again at the end.
    @Test func whyNothingIsWritten() {
        var phone = Phone()
        phone.dictation.isPaid = true
        phone.speak()
        phone.take(.modelOpened)
        #expect(phone.take(.voice([0.9, 0, 0, 0], round: 1)).isEmpty, "each time costs money")
        #expect(phone.take(.voice([0], round: 1)) == [.read(Self.voice, round: 1)])
        phone.take(.notRead(.offline, round: 1))
        #expect(phone.told.isEmpty && phone.dictation.stage == .listening)
        phone.take(.voice([0, 0, 0, 0], round: 1))
        #expect(phone.take(.microphoneClosed(round: 1)) == [.read(Self.voice, round: 1)])
        phone.take(.notRead(.wrongKey, round: 0))
        #expect(phone.dictation.stage == .writing)
        // Then it is still there, as often as one wants.
        for problem in [Dictation.Problem.offline, .noCredit, .wrongKey, .notWritten] {
            phone.take(.notRead(problem, round: 1))
            #expect(phone.dictation.stage == .waiting(problem) && phone.told.isEmpty && phone.written.isEmpty)
            // Late, or of no use now.
            for event in [Dictation.Event.notRead(.offline, round: 1), .microphoneClosed(round: 1), .microphoneFailed(round: 1), .heard([1, 2], round: 1), .voice([0.9], round: 1)] {
                #expect(phone.take(event).isEmpty)
            }
            // The model may be gone by then.
            if problem == .notWritten {
                #expect(phone.take(.warned) == [.dropModel])
                #expect(phone.take(.finished) == [.openModel])
                #expect(phone.take(.modelFailed).isEmpty && phone.dictation.stage == .waiting(.notWritten))
                #expect(phone.take(.finished) == [.openModel])
                #expect(phone.take(.modelOpened) == [.read(Self.voice, round: 1)])
            } else {
                #expect(phone.take(.finished) == [.read(Self.voice, round: 1)])
            }
            #expect(phone.dictation.stage == .writing)
        }
        phone.take(.read("Bună", round: 1, field: Self.field))
        #expect(phone.written == ["Bună"] && phone.dictation.stage == .off)
    }

    /// The cross, another field and the keyboard going away end it.
    @Test func whatWaitsCanBeLeft() {
        for event in [Dictation.Event.cancelled, .left, .field(UUID(), isPrivate: false), .field(nil, isPrivate: true)] {
            var phone = Phone()
            phone.speak()
            phone.take(.modelOpened)
            phone.take(.finished)
            phone.take(.microphoneClosed(round: 1))
            phone.take(.notRead(.offline, round: 1))
            #expect(!phone.take(event).contains(.closeMicrophone(round: 1)) && phone.dictation.stage == .off)
            phone.speak()
            #expect(phone.dictation.stage == .listening && phone.dictation.round == 2)
        }
    }

    /// Paid again after every breath, so only what is short.
    @Test func aLongOneIsSentOnce() {
        for (isPaid, seconds, isAhead) in [(true, 9, true), (true, 11, false), (false, 11, true), (false, 31, false)] {
            var phone = Phone()
            phone.dictation.isPaid = isPaid
            phone.take(.began(field: Self.field, problem: nil))
            phone.take(.modelOpened)
            for _ in 0..<seconds { phone.take(.heard(Self.voice, round: 1)) }
            let effects = phone.take(.voice([0.9, 0, 0, 0, 0], round: 1))
            #expect(effects.contains { if case .read = $0 { true } else { false } } == isAhead)
        }
    }

    @Test(arguments: [Dictation.Problem.wrongKey, .noCredit, .offline]) func thePhoneWritesInItsPlace(problem: Dictation.Problem) {
        var phone = Phone()
        for round in 1...2 {
            phone.speak()
            phone.take(.modelOpened)
            // While it reads ahead, and nobody has finished yet.
            phone.take(.voice([0.9, 0, 0, 0, 0], round: round))
            if round == 1 { phone.take(.helped(problem, round: 1)) }
            phone.take(.read("Bună", round: round, field: Self.field))
            #expect(phone.told.isEmpty == (round == 1 || problem == .offline), "not before the words, and not again after the next ones")
            phone.take(.voice([0, 0, 0, 0, 0, 0], round: round))
            phone.take(.read("Bună", round: round, field: Self.field))
            #expect(phone.written.count == round)
            #expect(phone.told == (problem == .offline ? [] : [problem]), "a key that doesn’t work has to be known")
        }
    }

    @Test func itWaitsLongerForTheFirstWord() {
        var pause = Pause()
        pause.hear(Array(repeating: 0.1, count: 20), each: 0.25)
        #expect(!pause.isOver && !pause.hasWords)
        pause.hear(Array(repeating: 0.1, count: 4), each: 0.25)
        #expect(pause.isOver)
        // The next time begins anew.
        var phone = Phone()
        phone.speak()
        phone.take(.voice(Array(repeating: 0, count: 20), round: 1))
        phone.take(.cancelled)
        phone.take(.microphoneClosed(round: 1))
        phone.speak()
        phone.take(.voice(Array(repeating: 0, count: 20), round: 2))
        #expect(phone.dictation.stage == .listening)
    }

    @Test func whatIsSaidIsWrittenOnce() {
        var phone = Phone()
        phone.speak()
        #expect(phone.dictation.stage == .listening && phone.dictation.seconds == 1)
        phone.take(.modelOpened)
        phone.take(.finished)
        #expect(phone.dictation.stage == .closing && !phone.listens)
        // The last word is still on its way.
        phone.take(.heard(Self.voice, round: 1))
        let effects = phone.take(.microphoneClosed(round: 1))
        #expect(effects == [.read(Self.voice + Self.voice, round: 1)] && phone.dictation.stage == .writing)
        phone.take(.read("Ne vedem la șapte.", round: 1, field: Self.field))
        phone.take(.read("Ne vedem la șapte.", round: 1, field: Self.field))
        #expect(phone.written == ["Ne vedem la șapte."] && phone.dictation.stage == .off && phone.told.isEmpty)
        // The model stays for the next time.
        #expect(phone.take(.began(field: phone.field, problem: nil)) == [.openMicrophone(round: 2)])
    }

    @Test func itWaitsForTheModel() {
        var phone = Phone()
        phone.speak()
        phone.take(.finished)
        #expect(phone.take(.microphoneClosed(round: 1)).isEmpty && phone.dictation.stage == .writing)
        #expect(phone.take(.modelOpened) == [.read(Self.voice, round: 1)])
        // A warning took it while somebody spoke: it is opened again.
        phone.take(.read("Da.", round: 1, field: Self.field))
        phone.speak()
        #expect(phone.take(.warned) == [.dropModel])
        phone.take(.finished)
        #expect(phone.take(.microphoneClosed(round: 2)) == [.openModel])
        #expect(phone.take(.warned).isEmpty, "what was said would be lost")
        phone.take(.modelOpened)
        phone.take(.read("Nu.", round: 2, field: Self.field))
        #expect(phone.written == ["Da.", "Nu."])
    }

    /// At every moment, and nothing is written after it.
    @Test func cancelWritesNothing() {
        let steps: [Dictation.Event] = [
            .microphoneOpened(round: 1), .heard(Self.voice, round: 1), .finished, .microphoneClosed(round: 1), .modelOpened, .read("Da.", round: 1, field: Self.field),
        ]
        for count in 0..<steps.count {
            for end in [Dictation.Event.cancelled, .left, .field(UUID(), isPrivate: false), .field(nil, isPrivate: true)] {
                var phone = Phone()
                phone.take(.began(field: phone.field, problem: nil))
                for step in steps.prefix(count) { phone.take(step) }
                phone.take(end)
                #expect(phone.dictation.stage == .off && !phone.listens && !phone.isReading)
                for step in steps.dropFirst(count) { phone.take(step) }
                #expect(phone.written.isEmpty && !phone.listens && phone.dictation.stage == .off)
            }
        }
    }

    @Test func problemsAreTold() {
        var phone = Phone()
        phone.take(.began(field: nil, problem: .noModel))
        #expect(phone.told == [.noModel] && !phone.listens && phone.dictation.stage == .off)
        phone.take(.began(field: phone.field, problem: nil))
        phone.take(.microphoneFailed(round: 1))
        #expect(phone.told.last == .noMicrophone && !phone.listens && phone.dictation.stage == .off)
        // Silence isn't given to the model, which would make up a word.
        phone.take(.began(field: phone.field, problem: nil))
        phone.take(.heard(Array(repeating: 12, count: 32_000), round: 2))
        phone.take(.finished)
        phone.take(.microphoneClosed(round: 2))
        #expect(phone.told.last == .nothingHeard && phone.dictation.stage == .off)
        // The model couldn't be opened: one speaks on, and it is tried again at the end.
        phone.speak()
        #expect(phone.take(.modelFailed).isEmpty && phone.listens)
        phone.take(.finished)
        #expect(phone.take(.microphoneClosed(round: 3)) == [.openModel])
        phone.take(.modelFailed)
        #expect(phone.dictation.stage == .waiting(.notWritten) && phone.written.isEmpty)
        phone.take(.cancelled)
        // Tapped twice, before anything was said: nothing happened.
        let before = phone.told
        phone.take(.began(field: phone.field, problem: nil))
        phone.take(.finished)
        #expect(phone.told == before && !phone.listens)
    }

    /// iOS ended the page with the microphone. What was said until then is written.
    @Test func aLostMicrophoneLosesNoWords() {
        for finishes in [false, true] {
            var phone = Phone()
            phone.speak()
            phone.take(.modelOpened)
            if finishes { phone.take(.finished) }
            #expect(phone.take(.microphoneFailed(round: 1)) == [.dropMicrophone, .read(Self.voice, round: 1)])
            phone.take(.microphoneClosed(round: 1))
            phone.take(.read("Da.", round: 1, field: Self.field))
            #expect(phone.written == ["Da."] && phone.told.isEmpty && phone.dictation.stage == .off)
        }
    }

    /// The model goes as soon as nobody waits for it.
    @Test func aWarningIsRemembered() {
        for end in [Dictation.Event.read("Da.", round: 1, field: Self.field), .cancelled] {
            var phone = Phone()
            phone.speak()
            phone.take(.modelOpened)
            phone.take(.finished)
            phone.take(.microphoneClosed(round: 1))
            #expect(phone.take(.warned).isEmpty && phone.hasModel)
            #expect(phone.take(end).last == .dropModel && !phone.dictation.hasModel)
        }
    }

    /// The words go where they were said, or nowhere, and then it is told.
    @Test func wordsKeepToTheirField() {
        for field in [nil, UUID(), Self.field] {
            var phone = Phone()
            phone.speak()
            // Between two readings of it the field may have no name.
            phone.take(.field(nil, isPrivate: false))
            #expect(phone.dictation.stage == .listening && phone.listens)
            phone.take(.modelOpened)
            phone.take(.finished)
            phone.take(.microphoneClosed(round: 1))
            phone.take(.read("Da.", round: 1, field: field))
            #expect(phone.written == (field == Self.field ? ["Da."] : []) && phone.told == (field == Self.field ? [] : [.notWritten]))
            #expect(phone.dictation.stage == .off)
        }
        var phone = Phone()
        phone.take(.began(field: nil, problem: nil))
        #expect(phone.told == [.notWritten] && !phone.listens)
    }

    @Test func itEndsByItselfAfterFiveMinutes() {
        var phone = Phone()
        phone.take(.began(field: phone.field, problem: nil))
        for _ in 0..<310 { phone.take(.heard(Self.voice, round: 1)) }
        #expect(phone.dictation.stage == .closing && phone.dictation.seconds == 300 && !phone.listens)
    }

    /// Anything in any order: no microphone without it being seen, and no words but those of a round that nobody ended.
    @Test func anyOrderIsSafe() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            var phone = Phone()
            var alive: Set<Int> = []
            for _ in 0..<60 {
                let round = max(phone.dictation.round - Int.random(in: 0...1, using: &random), 0)
                let wasOn = phone.dictation.stage.isOn
                let event: Dictation.Event = switch Int.random(in: 0..<18, using: &random) {
                case 0, 1: .began(field: phone.field, problem: nil)
                case 2: .finished
                case 3: .cancelled
                case 4: .microphoneOpened(round: round)
                case 5, 6: .heard(Array(Self.voice.prefix(4000)), round: round)
                case 7, 8: .microphoneClosed(round: round)
                case 9: .modelOpened
                case 10: Bool.random(using: &random) ? .modelFailed : .microphoneFailed(round: round)
                case 11: Int.random(in: 0..<4, using: &random) == 0 ? .notRead(.offline, round: round) : .read(String(round), round: round, field: Self.field)
                case 12: .warned
                case 16: .helped([.wrongKey, .offline].randomElement(using: &random)!, round: round)
                case 13...15: .voice([[0.9], [0, 0], [0, 0, 0, 0, 0]].randomElement(using: &random)!, round: round)
                default: Bool.random(using: &random) ? .left : .field(UUID(), isPrivate: false)
                }
                let count = phone.written.count
                phone.take(event)
                if !wasOn, phone.dictation.stage.isOn { alive.insert(phone.dictation.round) }
                switch event {
                case .cancelled, .left, .field: alive.remove(phone.dictation.round)
                default: break
                }
                if phone.written.count > count {
                    #expect(phone.written.count == count + 1 && alive.remove(Int(phone.written.last!)!) != nil)
                }
                #expect(phone.listens == phone.dictation.stage.isSpeaking)
            }
        }
    }

    // MARK: What is written

    /// - Parameter text: "|" is where the caret stands.
    private func written(_ said: String, in text: String = "|", _ traits: InputTraits = InputTraits(autocapitalization: .sentences)) -> String {
        let field = Field(text.replacing("|", with: ""))
        field.moveCursor(by: -text.split(separator: "|", omittingEmptySubsequences: false)[1].count)
        let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
        board.layOut(Place(width: 452, isShort: false))
        board.sync(traits)
        board.write(said: said)
        // Nothing is learned from it.
        #expect(board.engine.tally.words == 0)
        return field.string
    }

    @Test func wordsFitTheSentenceTheyAreIn() {
        #expect(written("Ne vedem la șapte.") == "Ne vedem la șapte. ")
        #expect(written("Ne vedem la șapte.", in: "Bună.|") == "Bună. Ne vedem la șapte. ")
        #expect(written("Ne vedem la șapte.", in: "Bună. |") == "Bună. Ne vedem la șapte. ")
        #expect(written("Ajung târziu.", in: "Cred că |") == "Cred că ajung târziu. ")
        #expect(written("The coffee shop.", in: "Ne vedem la|") == "Ne vedem la the coffee shop. ")
        #expect(written("Mâine.", in: "Vin | la tine") == "Vin mâine la tine")
        #expect(written("Vineri sau sâmbătă.", in: "| e bine?") == "Vineri sau sâmbătă e bine?")
        #expect(written("(da)", in: "x|y") == "x (da) y")
        #expect(written("Mâine.", in: "Vin|\nBine") == "Vin mâine. \nBine")
    }

    /// The next letter begins a new word, a comma stands where the space was, and undo takes all of it back.
    @Test func oneTypesOnAfterIt() {
        func after(_ keys: String, undone: Bool = false) -> String {
            let field = Field("Da")
            let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
            board.layOut(Place(width: 452, isShort: false))
            board.sync(InputTraits(autocapitalization: .sentences))
            board.write(said: "Ne vedem mâine")
            for key in keys { board.engine.handle(.type(Key(.character(String(key))), Tap(x: 0, y: 0, key: String(key))), in: field) }
            if undone { board.perform(.undo) }
            return field.string
        }
        #expect(after("") == "Da ne vedem mâine ")
        #expect(after("x") == "Da ne vedem mâine x")
        #expect(after(",") == "Da ne vedem mâine, " || after(",") == "Da ne vedem mâine,")
        #expect(after("", undone: true) == "Da")
    }

    /// One tap brings back what was heard, the next undo takes that away too, and redo goes the same way.
    @Test func whatWasHeardIsATapAway() {
        let field = Field("Da")
        let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
        board.layOut(Place(width: 452, isShort: false))
        board.sync(InputTraits(autocapitalization: .sentences))
        let (clean, heard) = ("Da ne vedem la opt. ", "Da ne vedem, ne vedem la șapte, nu, la opt. ")
        board.write(said: "Ne vedem la opt.", heard: "Ne vedem, ne vedem la șapte, nu, la opt.")
        #expect(field.string == clean && heard.hasSuffix(board.undoable ?? "-"))
        board.undoCorrection(to: "something else")
        #expect(field.string == clean)
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.string == heard && board.undoable == nil)
        board.perform(.redo)
        #expect(field.string == clean && board.undoable != nil)
        for _ in 0..<2 { board.perform(.undo) }
        #expect(field.string == "Da")
        for _ in 0..<2 { board.perform(.redo) }
        #expect(field.string == clean)
        board.perform(.undo)
        // It was spoken, not typed: nothing of it is learned, whatever comes after it.
        for key in ["x", " "] { board.engine.handle(.type(Key(key == " " ? .space : .character(key)), Tap(x: 0, y: 0, key: key)), in: field) }
        #expect(["ne", "vedem", "șapte", "opt"].allSatisfy { board.engine.corrector!.memory.count(of: $0) == 0 })
    }

    @Test func theWayBackEndsWithTheNextKey() {
        let field = Field()
        let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
        board.layOut(Place(width: 452, isShort: false))
        board.sync(InputTraits(autocapitalization: .sentences))
        board.write(said: "Bine.", heard: "Bine.")
        #expect(board.undoable == nil, "nothing was cleaned up")
        board.write(said: "Vin mâine.", heard: "Um, vin mâine.")
        #expect(board.undoable != nil)
        board.engine.handle(.type(Key(.character("d")), Tap(x: 0, y: 0, key: "d")), in: field)
        #expect(board.undoable == nil && field.string == "Bine. Vin mâine. D")
    }

    /// A key for it does nothing in a field for passwords.
    @Test func thePrivateFieldStaysUnheard() {
        let board = Board(document: Field(), settings: Settings())
        board.layOut(Place(width: 452, isShort: false))
        var asked: [KeyTool] = []
        board.asks = { asked.append($0) }
        board.sync(InputTraits(isPrivate: true))
        board.perform(.dictation)
        #expect(asked.isEmpty && board.face(of: KeyTool.dictation.key).isDimmed)
        board.sync(InputTraits())
        board.perform(.dictation)
        #expect(asked == [.dictation] && !board.face(of: KeyTool.dictation.key).isDimmed)
        #expect(!KeyTool.held.contains(.dictation))
    }

    // MARK: The blocks

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VOICE"] != nil)) func showVoice() throws {
        let sound = try Data(contentsOf: URL(filePath: ProcessInfo.processInfo.environment["VOICE"]!)).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        var bands = VoiceBands(count: 13)
        for at in stride(from: 0, to: sound.count - 512, by: 512) {
            print("V", bands.hear(sound[at..<at + 512]).map { String(Int(($0 * 9).rounded())) }.joined())
        }
    }

    @Test func blocksFollowTheVoice() throws {
        // Low and high tones are at the left and at the right.
        func loudest(_ hertz: Double) throws -> Int {
            var bands = VoiceBands(count: 13)
            let sound = (0..<VoiceBands.size).map { Int16(9000 * sin(2 * .pi * hertz * Double($0) / 16_000)) }
            let heard = bands.hear(sound[...])
            #expect(heard.count == 13 && heard.allSatisfy { (0...1).contains($0) })
            return try #require(heard.indices.max { heard[$0] < heard[$1] })
        }
        #expect(try loudest(150) <= 1 && loudest(800) > 3 && loudest(800) < 9 && loudest(5000) >= 11)
        var bands = VoiceBands(count: 13)
        #expect(bands.hear(Array(repeating: 0, count: VoiceBands.size)[...]).allSatisfy { $0 == 0 }, "a silent room")

        var blocks = Blocks(count: 13)
        for _ in 0..<4 { blocks.hear(Array(repeating: 1, count: 13)) }
        for _ in 0..<8 { blocks.step(1 / 60, stage: .listening) }
        #expect(blocks.levels.allSatisfy { $0 > 0.9 } && blocks.light(column: 6, row: 6, of: 7) > 0.9)
        // It comes down, and nothing is left but the lowest row.
        for _ in 0..<120 { blocks.step(1 / 60, stage: .listening) }
        #expect(blocks.levels.allSatisfy { $0 < 0.05 } && blocks.light(column: 6, row: 0, of: 7) == 1 && blocks.light(column: 6, row: 5, of: 7) < 0.1)
        // After a pause, or a microphone that was slow to open, they rise as before and stay as long as there is a voice.
        for _ in 0..<30 {
            for _ in 0..<2 { blocks.hear(Array(repeating: 1, count: 13)) }
            for _ in 0..<4 { blocks.step(1 / 60, stage: .listening) }
        }
        #expect(blocks.levels.allSatisfy { $0 > 0.9 })
        // The hill goes from left to right.
        var last = -1
        for _ in 0..<40 {
            blocks.step(1 / 60, stage: .writing)
            let at = blocks.levels.indices.max { blocks.levels[$0] < blocks.levels[$1] }!
            if blocks.levels[at] > 0.2 { #expect(at >= last); last = at }
        }
        #expect(last > 5)
    }

    /// They are seen on any board, whatever the light.
    @Test func blocksCanBeSeen() {
        for style in Style.made {
            for inDark in [true, false] {
                let theme = Theme(style.seen(inDark: inDark)).reading
                for palette in Palette.allCases {
                    for custom in [Tint.black, .white, Tint(0xFFF7C0), Tint(0x7A5CFF)] where palette == .custom || custom == .white {
                        let colors = Blocks.colors(palette.stops(custom: custom), count: 13, ink: theme.letters.legend, on: theme.board)
                        #expect(colors.count == 13)
                        for color in colors { #expect(color.contrast(with: theme.board) > 1.5, "\(style.name) \(palette) \(inDark)") }
                    }
                }
                #expect(Blocks.colors([], count: 7, ink: theme.letters.legend, on: theme.board).allSatisfy { $0 == theme.letters.legend })
            }
        }
    }

    @Test func colorsAreTheLightsUntilChosen() throws {
        var (settings, light) = (Settings(), LightSettings())
        #expect(settings.dictation.stops(in: light) == Palette.spectrum.stops(custom: light.color))
        light.press = .off
        #expect(settings.dictation.stops(in: light).isEmpty, "the letters' color")
        (settings.dictation.colors, settings.dictation.palette) = (.palette, .ocean)
        #expect(settings.dictation.stops(in: light) == Palette.ocean.stops(custom: light.color))
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
        #expect(!settings.isUsual(.dictation))
        settings.reset(.dictation)
        #expect(settings == Settings())
        #expect(try JSONDecoder().decode(DictationChoice.self, from: Data(#"{"colors":"later","palette":"ice"}"#.utf8)).palette == .ice)
    }

    /// The knob of before is still there, and a microphone takes its place.
    @Test func oneThingIsBesideTheWords() throws {
        func again(_ style: Style) throws -> Style { try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style)) }
        func read(_ json: String) throws -> Style { try JSONDecoder().decode(Style.self, from: Data(json.utf8)) }
        #expect(try read(#"{"id":"night","isDifference":true,"hasKnob":true}"#).beside == .knob)
        #expect(try read(#"{"id":"night","isDifference":true}"#).beside == .nothing)
        var style = Style.night
        (style.beside, style.microphone) = (.microphone, .studio)
        #expect(try again(style) == style && !style.isOriginal(.housing))
        var own = style.copy(named: "Mine")
        #expect(try again(own) == own)
        own.reset(.housing)
        #expect(own.beside == .nothing && own.microphone == .gray)
    }
}
