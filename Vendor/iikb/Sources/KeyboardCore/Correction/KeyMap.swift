/// Which key a touch means, worked out after every edit from where your taps for each key land and how likely each key
/// is next, so a touch costs a few multiplications. It holds only for the text it was made for.
public struct KeyMap: Sendable {
    let signature: String
    /// By their names: one that is on both halves of a split keyboard is under two thumbs.
    private let keys: [String: Entry]
    /// Ours: the sign just typed after a word, on the keys with the signs. A space comes next nearly always, and "heart,!Kimberly" was one
    /// that landed a little high.
    var sign: String?
    /// Ours: how likely shift comes next, where a tap on its edge may have meant the letter beside it.
    var shift: Double?
    /// Ours: how likely delete comes next, after another one, or after a tap that may have been meant for it and wrote the letter beside it. Who reaches
    /// for it and lands short got an "m" each time.
    var delete: Double?
    private let hasOdds: Bool
    /// How somebody taps a key that isn't learned, with each thumb.
    let usual: (left: Posterior, right: Posterior)

    private struct Entry: Sendable {
        let posterior: Posterior
        let logOdds: Double
        /// The same beside a digit.
        var besideDigit: Double { max(logOdds, Math.log(KeyMap.leastLetter)) }
    }

    /// `next` is how likely each key is next, by its label.
    /// - Parameter digit: how likely each digit is, where words are expected.
    init(grid: KeyGrid, touches: TouchModel.Layout, next: [String: Double]?, digit: Double = 1) {
        signature = grid.signature
        (hasOdds, usual) = (next != nil, (touches.posterior("", at: grid.rows.last?.first?.frame), touches.posterior("", at: grid.rows.last?.last?.frame)))
        var keys: [String: Entry] = [:]
        for row in grid.rows {
            for item in row {
                guard let label = item.key.label else { continue }
                let name = grid.name(of: label, at: item.frame)
                guard keys[name] == nil else { continue }
                keys[name] = Entry(
                    posterior: touches.posterior(label, at: item.frame),
                    logOdds: next.flatMap { ($0[label.lowercased()] ?? (Self.isDigit(label) ? digit : nil)).map(Math.log) } ?? 0)
            }
        }
        self.keys = keys
    }

    /// Ours: how likely each digit is to come next after a space, and inside a word, in the row above the letters. Counted as sure, as
    /// every key without odds is, the digits took the taps that land high on the top letters, and one word in five came out wrong.
    nonisolated(unsafe) public static var digitOdds = (first: 0.0005, inside: 0.00001)
    /// Ours: how likely a letter is at least, beside a digit inside a word. After "poziti", which is written "poziți", an "e" was thought to be
    /// less likely than any digit, and "poziti3" came out though the tap was on the e.
    nonisolated(unsafe) public static var leastLetter = 0.0001
    private static func isDigit(_ label: String) -> Bool { label.count == 1 && label.first?.isNumber == true }

    /// The borders as they rest, wherever nothing is known of the next letter.
    public init(_ touches: TouchModel, on grid: KeyGrid) { self.init(grid: grid, touches: touches.layout(grid), next: nil) }

    /// The touch model's likelihood for each key the tap reaches, times how likely that key is next. Keys without a
    /// label (shift, delete, return…) keep exactly the taps that land on them. Ours: so does the middle of every key.
    public func key(atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        guard let nearest = grid.index(atX: x, y: y) else { return nil }
        if let sign, let space = space(insteadOf: nearest, after: sign, atX: x, y: y, in: grid) { return space }
        if let letter = letter(insteadOf: nearest, atX: x, y: y, in: grid) { return letter }
        if let delete = delete(insteadOf: nearest, atX: x, y: y, in: grid) { return delete }
        guard grid.signature == signature, grid.rows[nearest.row][nearest.key].key.label != nil else { return nearest }
        let frame = grid.rows[nearest.row][nearest.key].frame
        if Self.isInTheMiddle(x, y, of: frame) { return nearest }
        var best = nearest
        var bestScore = -Double.infinity
        var (digit, letter): (Reach?, Double) = (nil, -.infinity)
        for (r, row) in grid.rows.enumerated() {
            for (k, item) in row.enumerated() {
                guard let label = item.key.label, grid.reaches(label, x: x, y: y), let entry = keys[grid.name(of: label, at: item.frame)] else {
                    continue
                }
                let cell = grid.cell(of: item.frame)
                let (u, v) = TouchModel.offset(x: x, y: y, in: cell)
                let fit = entry.posterior.logPredictive(u, v) - Math.log(cell.width * cell.height)
                let score = fit + entry.logOdds
                if Self.isDigit(label) {
                    if score > digit?.score ?? -.infinity { digit = Reach(row: r, key: k, score: score) }
                    continue
                }
                letter = max(letter, fit + entry.besideDigit)
                if score > bestScore { (best, bestScore) = ((r, k), score) }
            }
        }
        if let digit, digit.score > bestScore, digit.score > letter { return (digit.row, digit.key) }
        return best
    }

    /// Never for the same sign again ("..."), nor from the middle of a key.
    private func space(insteadOf nearest: (row: Int, key: Int), after sign: String, atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        let (key, frame) = grid.rows[nearest.row][nearest.key]
        guard case .character(let hit) = key.action, hit != sign, y > frame.midY + frame.height * 0.25, grid.reaches(" ", x: x, y: y) else { return nil }
        let below = nearest.row + 1
        guard below < grid.rows.count else { return nil }
        // A split keyboard has two.
        return grid.rows[below].firstIndex { $0.key.action == .space && x >= $0.frame.x && x <= $0.frame.x + $0.frame.width }.map { (below, $0) }
    }

    /// Never on delete itself: whoever sees it and taps it means it. A letter that landed there is found when its word is finished (`StrayDelete`).
    private func letter(insteadOf nearest: (row: Int, key: Int), atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        guard let shift, hasOdds, grid.signature == signature else { return nil }
        let (key, frame) = grid.rows[nearest.row][nearest.key]
        guard key.action == .shift, !Self.isInTheMiddle(x, y, of: frame), let best = letter(atX: x, y: y, in: grid) else { return nil }
        return best.score > fit(atX: x, y: y, on: frame, in: grid) + Math.log(shift) ? (best.row, best.key) : nil
    }

    /// Never from the middle of the letter.
    private func delete(insteadOf nearest: (row: Int, key: Int), atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        guard let delete, hasOdds, grid.signature == signature, let place = grid.delete, place.row == nearest.row else { return nil }
        let (key, frame) = grid.rows[nearest.row][nearest.key]
        guard key.label != nil, !Self.isInTheMiddle(x, y, of: frame), grid.isNearDelete(x: x, y: y), let best = letter(atX: x, y: y, in: grid) else { return nil }
        return fit(atX: x, y: y, on: grid.rows[place.row][place.key].frame, in: grid) + Math.log(delete) > best.score ? place : nil
    }

    /// How likely a tap was meant for delete, though it wrote a letter: from where it landed, and how likely that letter was there.
    func chanceOfDelete(atX x: Double, y: Double, in grid: KeyGrid) -> Double {
        guard hasOdds, grid.signature == signature, let place = grid.delete, grid.isNearDelete(x: x, y: y), let best = letter(atX: x, y: y, in: grid) else { return 0 }
        let score = fit(atX: x, y: y, on: grid.rows[place.row][place.key].frame, in: grid) + Math.log(delete ?? Self.edgeOdds.delete)
        return 1 / (1 + Math.exp(best.score - score))
    }

    private static func isInTheMiddle(_ x: Double, _ y: Double, of frame: Rect) -> Bool {
        abs(x - frame.midX) < frame.width * 0.25 && abs(y - frame.midY) < frame.height * 0.25
    }

    /// How well a tap fits a key that isn't learned.
    private func fit(atX x: Double, y: Double, on frame: Rect, in grid: KeyGrid) -> Double {
        fit(atX: x, y: y, grid.isRight(frame) ? usual.right : usual.left, grid.cell(of: frame))
    }

    private func fit(atX x: Double, y: Double, _ posterior: Posterior, _ cell: Rect) -> Double {
        let (u, v) = TouchModel.offset(x: x, y: y, in: cell)
        return posterior.logPredictive(u, v) - Math.log(cell.width * cell.height)
    }

    /// The likeliest letter that a tap reaches.
    private func letter(atX x: Double, y: Double, in grid: KeyGrid) -> Reach? {
        var best: Reach?
        for (r, row) in grid.rows.enumerated() {
            for (k, item) in row.enumerated() {
                guard let label = item.key.label, label != " ", !Self.isDigit(label), grid.reaches(label, x: x, y: y), let entry = keys[grid.name(of: label, at: item.frame)] else { continue }
                let score = fit(atX: x, y: y, entry.posterior, grid.cell(of: item.frame)) + entry.logOdds
                if score > best?.score ?? -.infinity { best = Reach(row: r, key: k, score: score) }
            }
        }
        return best
    }

    /// How often each is the next key: delete, and shift after a letter and where a word begins.
    nonisolated(unsafe) public static var edgeOdds = (delete: 0.003, shift: 0.004, shiftFirst: 0.05)

    private struct Reach {
        var row: Int, key: Int, score: Double
    }
}

extension Corrector {
    /// The key map for the next touch after `prefix` (`nil` where words aren't expected).
    func keyMap(after prefix: String?) -> KeyMap {
        let next = prefix.flatMap { prefix in
            lexicon.map { letters($0).keyOdds(languageModel($0).next(after: prefix.lowercased())) }
        }
        let digit = prefix?.isEmpty == true ? KeyMap.digitOdds.first : KeyMap.digitOdds.inside
        return KeyMap(grid: grid, touches: memory.touches.layout(grid), next: next, digit: digit)
    }
}
