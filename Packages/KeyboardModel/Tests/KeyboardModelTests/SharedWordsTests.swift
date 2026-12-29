@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// iOS makes a keyboard for each app, and more when the phone folds, all in one process. They share the words, and each has its own keys. When the last
/// one laid out decided for all, "hello there my friend" was "feet refere vr detects", until the one in use laid out its keys again.
struct SharedWordsTests {
    private static let lists = WordLists()
    private static let text = "hello there my friend call me when you are home "

    private struct Way: Sendable {
        var place: Place, isSplit = false
        static let all = [Way(place: places[0]), Way(place: places[1]), Way(place: places[2]), Way(place: places[2], isSplit: true), Way(place: places[3]), Way(place: places[3], isSplit: true)]
    }

    private static func board(_ way: Way, _ corrector: Corrector, tools: Bool = true) -> (board: Board, field: Field) {
        let field = Field()
        var settings = plain
        settings.showsTools = tools
        let board = Board(document: field, settings: settings, corrector: corrector)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.layOut(way.place)
        board.splits = [board.posture: way.isSplit]
        return (board, field)
    }

    /// As when another app was used while the phone was held another way.
    @Test func anotherKeyboardLaysOutItsKeys() async {
        let ways = Way.all
        let written = await spread(ways.count * ways.count) { index -> String in
            let corrector = Self.lists.corrector()
            let mine = Self.board(ways[index / ways.count], corrector)
            let other = Self.board(ways[index % ways.count], corrector)
            var time = 0.0
            mine.board.type(Self.text, at: &time)
            return withExtendedLifetime(other) { mine.field.string }
        }
        #expect(written == Array(repeating: Self.text, count: written.count))
    }

    /// iOS lays out keyboards that never come up, also in the middle of a word.
    @Test func hiddenKeyboardIsLaidOutWhileTyping() {
        let corrector = Self.lists.corrector()
        let (mine, hidden) = (Self.board(Way.all[5], corrector), Self.board(Way.all[0], corrector))
        var time = 0.0
        for (place, letter) in Self.text.enumerated() {
            mine.board.type(String(letter), at: &time)
            hidden.board.layOut(Place(width: place.isMultiple(of: 2) ? 466 : 452, isShort: false))
        }
        #expect(mine.field.string == Self.text)
    }

    /// Both are typed on in turns. What each teaches belongs to its own keys.
    @Test func eachTeachesItsOwnKeys() {
        let corrector = Self.lists.corrector()
        let (one, two) = (Self.board(Way.all[0], corrector), Self.board(Way.all[5], corrector))
        var time = 0.0
        for word in Self.text.split(separator: " ") {
            one.board.type(word + " ", at: &time)
            two.board.type(word + " ", at: &time)
        }
        #expect([one.field.string, two.field.string] == [Self.text, Self.text])
        let touches = corrector.memory.touches
        #expect(touches.signatures.count == 2)
        for board in [one.board, two.board] {
            for letter in ["e", "m", "l"] {
                let center = touches.center(of: letter, on: board.grid)
                #expect(abs(center.x) < 0.02 && abs(center.y) < 0.02, "\(letter) \(center) \(board.grid.signature)")
            }
        }
    }

    /// The words come later than the keys, from a keyboard that is laid out another way.
    @Test func wordsComeLater() {
        let corrector = Self.lists.corrector()
        let field = Field(), board = Board(document: field, settings: plain)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.layOut(places[3])
        let other = Self.board(Way.all[0], corrector)
        board.use(corrector)
        other.board.layOut(places[2])
        var time = 0.0
        board.type(Self.text, at: &time)
        #expect(field.string == Self.text)
    }

    /// Some letters come before the words, and the phone is opened between them.
    @Test func keysMoveBeforeTheWordsCome() {
        let field = Field(), board = Board(document: field, settings: plain)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.layOut(places[0])
        var time = 0.0
        board.type("hel", at: &time)
        board.layOut(places[3])
        board.type("lo", at: &time)
        board.use(Self.lists.corrector())
        board.type(" there ", at: &time)
        #expect(field.string == "hello there ")
    }

    /// Both rank on other threads, and each asks for the words while the other's are ranked. Nobody ranks for nothing.
    @Test func bothRankAtOnce() throws {
        let corrector = Self.lists.corrector()
        let boards = [Self.board(Way.all[0], corrector).board, Self.board(Way.all[5], corrector).board]
        var time = 0.0
        for board in boards { board.ranksElsewhere = true }
        for board in boards { board.type("hel", at: &time) }
        var jobs = boards.map { $0.suggestionJob() }
        for (place, board) in boards.enumerated() {
            jobs[place]?.run()
            board.finish(try #require(jobs[place]))
            #expect(board.suggestionJob() == nil && !board.suggestions.isEmpty)
        }
        #expect(boards[0].suggestions == boards[1].suggestions)
        // One that was ranked for keys that are gone is not taken.
        boards[0].type("l", at: &time)
        var job = try #require(boards[0].suggestionJob())
        job.run()
        boards[0].layOut(places[2])
        boards[0].finish(job)
        #expect(boards[0].suggestionJob() != nil)
    }
}
