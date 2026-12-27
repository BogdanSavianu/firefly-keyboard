import Foundation
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// Another grip moves all keys at once.
struct GripTests {
    private let grid = Board.plain(Field(), Place(width: Posture.folded.usualWidth, isShort: false)).grid

    /// Taps on these letters, each this far from the middle of its key, in keys.
    private func taps(_ letters: String, x: Double, y: Double) -> [TapSample] {
        letters.map { letter in
            let frame = grid.cell(of: grid.frame(of: String(letter))!)
            return TapSample(tap: Tap(x: frame.midX + x * frame.width, y: frame.midY + y * frame.height, key: String(letter)), intended: String(letter))
        }
    }

    @Test func aFewTapsAnywhereMoveTheRareKeysToo() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etaoinshrdluqxz", x: 0.02, y: 0), on: grid) }
        #expect(abs(model.center(of: "q", on: grid).y) < 0.03)
        // The phone is held lower: every tap lands higher. "q" was not among them.
        for _ in 0..<2 { model.learn(taps("etaoinsh", x: 0.02, y: -0.35), on: grid) }
        #expect(model.center(of: "q", on: grid).y < -0.18)
        // And back.
        for _ in 0..<2 { model.learn(taps("etaoinsh", x: 0.02, y: 0), on: grid) }
        #expect(model.center(of: "q", on: grid).y > -0.12)
    }

    /// One key that is missed in a way of its own moves no other.
    @Test func oneKeyMovesAlone() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etaoinshrdluqxz", x: 0, y: 0), on: grid) }
        for _ in 0..<6 { model.learn(taps("etaoinsh", x: 0, y: 0) + taps("m", x: -0.4, y: 0), on: grid) }
        #expect(model.center(of: "m", on: grid).x < -0.25)
        #expect(abs(model.center(of: "q", on: grid).x) < 0.08)
    }

    /// A tap in the middle of a key that was never tapped speaks for that key: clearly after a third of a key, and among untapped keys however far the
    /// hand went. (A neighbor that was itself tapped 0.6 of a key away has nearly the same claim, with the shift or without.)
    @Test(arguments: [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)])
    func theMiddleOfAnUntappedKeyStaysItsOwn(x: Double, y: Double) {
        for (size, others, lead) in [(0.35, "abcdefghijklmnopqrstuvwxyz", 4.0), (0.6, "bcfgjkmpqvwxyz", 1.5), (0.9, "bcfgjkmpqvwxyz", 0.5)] {
            var model = TouchModel()
            for _ in 0..<20 { model.learn(taps("etaoinshrdlu", x: 0, y: 0), on: grid) }
            for _ in 0..<8 { model.learn(taps("etaoinsh", x: x * size, y: y * size), on: grid) }
            for key in ["j", "g", "k", "w", "f"] {
                let middle = grid.cell(of: grid.frame(of: key)!)
                func fits(_ label: String) -> Double { model.logLikelihood(x: middle.midX, y: middle.midY, for: label, on: grid)! }
                for other in others.map(String.init) where other != key { #expect(fits(key) > fits(other) + lead, "\(size): \(key) \(other)") }
            }
        }
    }

    /// The border between two keys that were never tapped follows the hand, and the space bar has a grip of its own.
    @Test func theBordersOfUntappedKeysMoveAndSpaceDoesNot() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etaoinshrdlu", x: 0, y: 0), on: grid) }
        let j = grid.cell(of: grid.frame(of: "j")!)
        func typed() -> String? {
            KeyMap(model, on: grid).key(atX: j.midX + j.width * 0.6, y: j.midY, in: grid).flatMap { grid.rows[$0.row][$0.key].key.label }
        }
        #expect(typed() == "k")
        for _ in 0..<3 { model.learn(taps("etaoinsh", x: 0.35, y: 0), on: grid) }
        #expect(typed() == "j")
        #expect(model.center(of: " ", on: grid) == (0, 0))
    }

    @Test func itIsSavedAndForgotten() throws {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etaoinshrdluqxz", x: 0, y: 0), on: grid) }
        model.learn(taps("etaoinsh", x: 0, y: -0.35), on: grid)
        let again = try JSONDecoder().decode(TouchModel.self, from: JSONEncoder().encode(model))
        #expect(again.center(of: "q", on: grid) == model.center(of: "q", on: grid))
        model.forget(grid.signature)
        #expect(model.center(of: "q", on: grid) == (0, 0))
    }
}
