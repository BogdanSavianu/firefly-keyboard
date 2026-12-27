/// Ours, not iikb's. Makes the words of one or two chosen languages from wherever each lies, in the formats of `Lexicon` and `WordPairs`, as
/// `Tools/words/build.py` makes those of Romanian and English. The app does it once, when languages are chosen: a keyboard hasn't the memory.
public struct JoinedWords: Sendable {
    public let lexicon: [UInt8]
    public let pairs: [UInt8]

    /// One language, in words that may hold more than that.
    public struct Source: Sendable {
        let pairs: WordPairs
        let table: Int

        public init?(_ language: String, in pairs: WordPairs) {
            guard let table = pairs.languages.firstIndex(of: language) else { return nil }
            (self.pairs, self.table) = (pairs, table)
        }
    }

    private struct Word {
        /// The places of its letters among all letters.
        var letters: [UInt8]
        /// Its number in each source, and how likely it is in that language. A word of the other language in the same file is never one of this, and
        /// still says what comes after it.
        var numbers: [Int?]
        var alone: [Double]
        var flags: UInt8
        var link: Double
    }

    public init(_ sources: [Source]) {
        let letters = Set(sources.flatMap(\.pairs.lexicon.letters)).sorted { $0.unicodeScalars.first!.value < $1.unicodeScalars.first!.value }
        let words = Self.words(of: sources, letters: letters)
        var newNumbers = sources.map { [UInt32](repeating: .max, count: $0.pairs.words) }
        for (number, word) in words.enumerated() {
            for (source, old) in word.numbers.enumerated() { if let old { newNumbers[source][old] = UInt32(number) } }
        }
        var ends: [Int] = [], nodes = [Int](repeating: 0, count: words.count), nodeCount = 0
        lexicon = Self.lexicon(of: words, letters: letters, ends: &ends, nodes: &nodes, nodeCount: &nodeCount)

        var data = Array("KWP2".utf8)
        func add(_ value: Int) { for shift in stride(from: 0, to: 32, by: 8) { data.append(UInt8(truncatingIfNeeded: value >> shift)) } }
        let hyphened = Set(sources.enumerated().flatMap { at, source in
            source.pairs.hyphenedWords(in: source.table).compactMap { newNumbers[at][$0] == .max ? nil : Int(newNumbers[at][$0]) }
        }).sorted()
        for value in [words.count, nodeCount, hyphened.count, sources.count] { add(value) }
        var seen = 0
        for start in stride(from: 0, to: nodeCount, by: 64) {
            while seen < ends.count, ends[seen] < start { seen += 1 }
            add(seen)
        }
        var wordAt = [Int: Int](minimumCapacity: words.count)
        for (word, node) in nodes.enumerated() { wordAt[node] = word }
        for node in ends { add(wordAt[node]!) }
        for node in nodes { add(node) }
        for word in hyphened { add(word) }

        for (at, source) in sources.enumerated() {
            let places = words.map { word in word.numbers[at].map { ($0, false) } }
                + hyphened.map { word in words[word].numbers[at].map { ($0, true) } }
            var flat: [UInt32] = [], rests: [UInt8] = []
            add(0)
            for place in places.map({ $0.flatMap { source.pairs.place(ofNumber: $0.0, hyphened: $0.1) } }) + [source.pairs.startPlace] {
                if let place {
                    let (list, rest) = source.pairs.list(at: place, in: source.table)
                    for entry in list where newNumbers[at][Int(entry >> 8)] != .max { flat.append(newNumbers[at][Int(entry >> 8)] << 8 | entry & 255) }
                    rests.append(rest)
                } else {
                    rests.append(0)
                }
                add(flat.count)
            }
            data.reserveCapacity(data.count + flat.count * 4 + words.count + rests.count)
            for entry in flat { add(Int(entry)) }
            for word in words { data.append(Self.tenths(word.alone[at])) }
            data += rests
            data += [UInt8](repeating: 0, count: (4 - data.count % 4) % 4)
        }
        for word in words { data.append(UInt8((255 * word.link).rounded())) }
        data += Self.spelled(words, letters: letters.count)
        data += [UInt8](repeating: 0, count: (4 - data.count % 4) % 4)
        pairs = data
    }

    private static func tenths(_ p: Double) -> UInt8 { p <= 0 ? 0 : UInt8(min(max((-Math.log(p) * 10).rounded(.toNearestOrEven), 1), 255)) }

    /// The words of all sources, in the order of their letters.
    private static func words(of sources: [Source], letters: [String]) -> [Word] {
        let places = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($1, UInt8($0)) })
        var lists: [[Word]] = []
        for (at, source) in sources.enumerated() {
            let lexicon = source.pairs.lexicon, own = lexicon.letters.map { places[$0]! }
            var (list, number, line): ([Word], Int, [UInt8]) = ([], 0, [])
            func visit(_ node: Lexicon.Node) {
                if lexicon.logWord(node) != nil {
                    var word = Word(letters: line, numbers: .init(repeating: nil, count: sources.count), alone: .init(repeating: 0, count: sources.count),
                        flags: lexicon.flags(node), link: source.pairs.link(number))
                    (word.numbers[at], word.alone[at]) = (number, source.pairs.alone(number, in: source.table))
                    list.append(word)
                    number += 1
                }
                for child in lexicon.children(node) {
                    line.append(own[Int(lexicon.letter(child))])
                    visit(child)
                    line.removeLast()
                }
            }
            visit(lexicon.root)
            lists.append(list)
        }
        return lists.dropFirst().reduce(lists[0]) { merged($0, $1) }.filter { $0.alone.contains { $0 > 0 } }
    }

    private static func merged(_ a: [Word], _ b: [Word]) -> [Word] {
        var (all, i, j): ([Word], Int, Int) = ([], 0, 0)
        all.reserveCapacity(a.count + b.count)
        while i < a.count, j < b.count {
            if a[i].letters == b[j].letters {
                all.append(both(a[i], b[j]))
                (i, j) = (i + 1, j + 1)
            } else if a[i].letters.lexicographicallyPrecedes(b[j].letters) {
                all.append(a[i])
                i += 1
            } else {
                all.append(b[j])
                j += 1
            }
        }
        return all + a[i...] + b[j...]
    }

    /// A word two languages have: written as in both, or as in the one that has it far more often ("Haus" is hardly ever seen in Romanian), or in small
    /// letters. Whether it is offered, the one with far more of it says
    /// too: "slut" is the end in Swedish, and "cazzo" is no Romanian. An ending only when it is one in both, else what either says.
    private static func both(_ a: Word, _ b: Word) -> Word {
        var word = a
        for (at, number) in b.numbers.enumerated() where number != nil { (word.numbers[at], word.alone[at]) = (number, b.alone[at]) }
        let (one, other) = (a.alone.reduce(0, +), b.alone.reduce(0, +))
        guard one > 0, other > 0 else {
            if other > 0 { (word.flags, word.link) = (b.flags, b.link) }
            return word
        }
        let (looks, endings, quiet) = (Lexicon.looks, Lexicon.endings, Lexicon.quiet)
        let look = a.flags & looks == b.flags & looks || one > 10 * other ? a.flags & looks : other > 10 * one ? b.flags & looks : 0
        let silence = (one > 10 * other ? a.flags : other > 10 * one ? b.flags : a.flags | b.flags) & quiet
        word.flags = look | silence | a.flags & b.flags & endings | (a.flags | b.flags) & ~(looks | endings | quiet)
        word.link = (a.link * one + b.link * other) / (one + other)
        return word
    }

    /// Level by level, the children of a node side by side. A node is the words that begin like it, which stand side by side.
    private static func lexicon(of words: [Word], letters: [String], ends: inout [Int], nodes: inout [Int], nodeCount: inout Int) -> [UInt8] {
        struct Node { var from: Int, to: Int, depth: Int, letter: UInt8, isLast: Bool }
        var sums = [0.0]
        for word in words { sums.append(sums.last! + word.alone.reduce(0, +) / Double(word.alone.count)) }
        var order = [Node(from: 0, to: words.count, depth: 0, letter: 0, isLast: true)]
        var body: [UInt8] = [], at = 0
        while at < order.count {
            let node = order[at]
            var (from, word, flags): (Int, UInt8, UInt8) = (node.from, 0, node.isLast ? 1 : 0)
            if from < node.to, words[from].letters.count == node.depth {
                word = tenths(sums[from + 1] - sums[from])
                flags |= words[from].flags
                ends.append(at)
                nodes[from] = at
                from += 1
            }
            let first = from < node.to ? order.count : 0
            while from < node.to {
                let letter = words[from].letters[node.depth]
                var to = from + 1
                while to < node.to, words[to].letters[node.depth] == letter { to += 1 }
                order.append(Node(from: from, to: to, depth: node.depth + 1, letter: letter, isLast: to == node.to))
                from = to
            }
            body += [node.letter, word, tenths(min(sums[node.to] - sums[node.from], 1)), flags]
            for shift in stride(from: 0, to: 32, by: 8) { body.append(UInt8(truncatingIfNeeded: first >> shift)) }
            at += 1
        }
        nodeCount = order.count
        let spelled = Array(letters.joined(separator: "\n").utf8)
        var data = Lexicon.header
        for value in [order.count, spelled.count] { for shift in stride(from: 0, to: 32, by: 8) { data.append(UInt8(truncatingIfNeeded: value >> shift)) } }
        data += spelled
        data += [UInt8](repeating: 0, count: (8 - data.count % 8) % 8)
        return data + body
    }

    /// How likely each letter is after the two before it, in all words: what a word nobody knows looks like.
    private static func spelled(_ words: [Word], letters: Int) -> [UInt8] {
        let size = letters + 1
        var (one, two, three) = ([Double](repeating: 0, count: size), [Double](repeating: 0, count: size * size), [Double](repeating: 0, count: size * size * size))
        for word in words {
            var (a, b) = (size - 1, size - 1)
            for c in word.letters.map(Int.init) + [size - 1] {
                one[c] += 1
                two[b * size + c] += 1
                three[(a * size + b) * size + c] += 1
                (a, b) = (b, c)
            }
        }
        let total = one.reduce(0, +)
        let pairs = (0..<size).map { b in two[(b * size)..<((b + 1) * size)].reduce(0, +) }
        let triples = (0..<(size * size)).map { ab in three[(ab * size)..<((ab + 1) * size)].reduce(0, +) }
        var table: [UInt8] = []
        table.reserveCapacity(size * size * size)
        for ab in 0..<(size * size) {
            for c in 0..<size {
                var p = (one[c] + 1) / (total + Double(size))
                p = (two[ab % size * size + c] + 20 * p) / (pairs[ab % size] + 20)
                table.append(tenths((three[ab * size + c] + 20 * p) / (triples[ab] + 20)))
            }
        }
        return table
    }
}
