import Foundation
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// The halves of a split keyboard, each under a thumb of its own. G, V and space are on both.
struct HalvesTests {
    private let grid: KeyGrid

    init() {
        var settings = Settings()
        settings.split = .turned
        grid = Board.plain(Field(), Place(width: Posture.openTurned.usualWidth, isShort: false), settings: settings).grid
    }

    private func frames(_ label: String) -> [Rect] { grid.rows.joined().filter { $0.key.label == label }.map(\.frame) }

    /// Taps on these letters under one thumb, each this far from the middle of its key, in keys.
    private func taps(_ letters: String, onRight: Bool, x: Double, y: Double = 0) -> [TapSample] {
        letters.map { letter in
            let found = frames(String(letter))
            let frame = grid.cell(of: onRight ? found.last! : found.first!)
            return TapSample(tap: Tap(x: frame.midX + x * frame.width, y: frame.midY + y * frame.height, key: String(letter)), intended: String(letter))
        }
    }

    /// How far a key's taps are thought to land from its middle, on this half.
    private func center(_ label: String, onRight: Bool, _ model: TouchModel) -> (x: Double, y: Double) {
        model.layout(grid).posterior(label, at: onRight ? frames(label).last : frames(label).first).mean
    }

    @Test func bothHalvesHaveTheirOwn() {
        #expect(grid.isSplit && ["g", "v", " "].allSatisfy { frames($0).count == 2 } && frames("t").count == 1)
        #expect(grid.isRight(frames("g")[1]) && !grid.isRight(frames("g")[0]))
        #expect(!Board.plain(Field()).grid.isSplit)
    }

    /// Both thumbs teach one G: apart, they learned slower and typed no better.
    @Test(arguments: ["g", "v", " "]) func bothTeachOneKey(label: String) {
        var model = TouchModel()
        for _ in 0..<30 { model.learn(taps(label, onRight: true, x: 0.25), on: grid) }
        #expect(center(label, onRight: false, model).x > 0.15 && center(label, onRight: true, model).x > 0.15)
        #expect(model.taps(for: label, on: grid) == 30)
    }

    /// The edge of shift is weighed like the letters beside it, which moved with the left thumb.
    @Test func shiftMovesWithTheLeftThumb() throws {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etasrdcf", onRight: false, x: 0) + taps("oinhulmk", onRight: true, x: 0), on: grid) }
        for _ in 0..<5 { model.learn(taps("etas", onRight: false, x: -0.3) + taps("oinh", onRight: true, x: 0), on: grid) }
        let layout = model.layout(grid)
        let (z, shift) = (layout.posterior("z", at: frames("z")[0]).mean.x, KeyMap(model, on: grid).usual.left.mean.x)
        #expect(z < -0.15 && abs(z - shift) < 0.03)
        #expect(abs(KeyMap(model, on: grid).usual.right.mean.x) < 0.1)
    }

    /// In the app's heat map.
    @Test func theTapsAreShownWhereTheyWere() throws {
        var model = TouchModel()
        model.learn(taps("gv ", onRight: true, x: 0) + taps("g", onRight: false, x: 0), on: grid)
        let middle = grid.width / 2
        #expect(model.recent(on: grid).count { $0.x > middle } == 3 && model.recent(on: grid).count { $0.x < middle } == 1)
        let aims = model.aims(on: grid).filter { $0.key.label == "g" }
        #expect(aims.map(\.recent.count) == [1, 1])
    }

    /// Between two keys that were never tapped, the border goes along only on the half whose thumb moved.
    @Test func theBordersOfOneHalfMove() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etasrdcf", onRight: false, x: 0) + taps("oinhulmk", onRight: true, x: 0), on: grid) }
        for _ in 0..<5 { model.learn(taps("etas", onRight: false, x: 0) + taps("oinh", onRight: true, x: 0.35), on: grid) }
        let map = KeyMap(model, on: grid)
        func typed(_ frame: Rect) -> String? {
            let cell = grid.cell(of: frame)
            return map.key(atX: cell.midX + 0.58 * cell.width, y: cell.midY, in: grid).flatMap { grid.rows[$0.row][$0.key].key.label }
        }
        #expect(typed(frames("v")[1]) == "v" && typed(frames("z")[0]) == "x")
    }

    /// One thumb that moves takes the rare keys of its half along, and none of the other's.
    @Test func oneThumbMovesAlone() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etasrdcf", onRight: false, x: 0) + taps("oinhulmk", onRight: true, x: 0), on: grid) }
        for _ in 0..<5 { model.learn(taps("etas", onRight: false, x: 0) + taps("oinh", onRight: true, x: 0, y: -0.35), on: grid) }
        #expect(center("j", onRight: true, model).y < -0.18)
        #expect(abs(center("q", onRight: false, model).y) < 0.1)
    }

    /// The whole phone held another way: taps of either thumb move the rare keys of both.
    @Test func bothThumbsMoveTogether() {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etasrdcf", onRight: false, x: 0) + taps("oinhulmk", onRight: true, x: 0), on: grid) }
        for _ in 0..<3 { model.learn(taps("etas", onRight: false, x: 0, y: -0.35) + taps("oinh", onRight: true, x: 0, y: -0.35), on: grid) }
        #expect(center("j", onRight: true, model).y < -0.18 && center("q", onRight: false, model).y < -0.18)
    }

    @Test func bothAreSavedAndForgotten() throws {
        var model = TouchModel()
        for _ in 0..<20 { model.learn(taps("etasg ", onRight: false, x: 0) + taps("oinhg ", onRight: true, x: 0), on: grid) }
        for _ in 0..<5 { model.learn(taps("oinh", onRight: true, x: 0, y: -0.35) + taps("etas", onRight: false, x: 0, y: 0.35), on: grid) }
        #expect(center("q", onRight: false, model).y > 0.1)
        let again = try JSONDecoder().decode(TouchModel.self, from: JSONEncoder().encode(model))
        #expect(again == model && center("j", onRight: true, again) == center("j", onRight: true, model))
        model.forget(grid.signature)
        for label in ["j", "g", " "] { #expect(center(label, onRight: true, model) == (0, 0)) }
        #expect(center("q", onRight: false, model) == (0, 0) && model.recent(on: grid).isEmpty)
    }
}
