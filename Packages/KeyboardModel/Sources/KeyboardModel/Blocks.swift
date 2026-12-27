import Accelerate
import Foundation

/// How loud a voice is in each part of its range, from low to high, 0 to 1. As loud for somebody who whispers as for somebody who shouts.
public struct VoiceBands: Sendable {
    /// So many samples at a time, a thirtieth of a second.
    public static let size = 512
    private static let bins = size / 2
    /// Where a voice begins and ends, in Hertz, and what is seen of it, in decibels.
    private static let (low, high, seen) = (110.0, 5000.0, 34.0)

    /// The first bin of each band, and the one after the last.
    private let edges: [Int]
    private let hann = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    /// The loudest lately. It falls slowly, and never so low that a quiet room would look like a voice.
    private var top = VoiceBands.least
    private static let (least, fall) = (-38.0, 6.0)

    public init(count: Int) {
        let step = Double(Dictation.rate) / Double(Self.size)
        var edges = (0...count).map { Int((Self.low * pow(Self.high / Self.low, Double($0) / Double(count)) / step).rounded()) }
        // Low ones are narrower than a bin.
        for at in 1...count where edges[at] <= edges[at - 1] { edges[at] = edges[at - 1] + 1 }
        self.edges = edges
    }

    public mutating func hear(_ sound: ArraySlice<Int16>) -> [Double] {
        guard sound.count == Self.size else { return Array(repeating: 0, count: edges.count - 1) }
        let part = vDSP.multiply(vDSP.multiply(1 / 32768, vDSP.integerToFloatingPoint(sound, floatingPointType: Float.self)), hann)
        let power = Self.power(of: part)
        let loud = edges.indices.dropLast().map { band in
            let mean = Double(power[edges[band]..<edges[band + 1]].reduce(0, +)) / Double(edges[band + 1] - edges[band])
            // A voice has less the higher it goes, and would only be seen at the left.
            return 10 * log10(mean + 1e-12) + 6.5 * log2(Double(edges[band] + edges[band + 1]) / Double(2 * edges[0]))
        }
        top = max(loud.max() ?? 0, top - Self.fall * Double(Self.size) / Double(Dictation.rate), Self.least)
        return loud.map { pow(min(max(($0 - top + Self.seen) / Self.seen, 0), 1), 1.35) }
    }

    private nonisolated(unsafe) static let transform = try? vDSP.DiscreteFourierTransform(
        count: size, direction: .forward, transformType: .complexComplex, ofType: Float.self)

    /// In each bin, 1 for the loudest there can be.
    private static func power(of part: [Float]) -> [Float] {
        let zeros = [Float](repeating: 0, count: size)
        guard let transform else { return zeros }
        let (real, imaginary) = transform.transform(real: part, imaginary: zeros)
        return (0..<bins).map { (real[$0] * real[$0] + imaginary[$0] * imaginary[$0]) * pow(4 / Float(size), 2) }
    }
}

/// The columns of blocks in the bar, as they are at one moment. They rise at once and come down slower, and a block of each waits at the top.
public struct Blocks: Sendable {
    public private(set) var levels: [Double]
    public private(set) var tops: [Double]
    private var waits: [Double]
    /// What was heard and is still to be shown: the sound comes in larger pieces than pictures.
    private var heard: [[Double]] = []
    private var shown: [Double] = []
    private var age = 0.0, silence = 0.0, writing = 0.0

    /// Nothing falls any more.
    public var isAtRest: Bool { (levels + tops).allSatisfy { $0 < 0.004 } }

    public init(count: Int) { (levels, tops, waits) = (Array(repeating: 0, count: count), Array(repeating: 0, count: count), Array(repeating: 0, count: count)) }

    public mutating func hear(_ bands: [Double]) {
        // More than these would show what was said long before.
        heard = heard.suffix(7) + [bands]
    }

    private static let each = Double(VoiceBands.size) / Double(Dictation.rate)

    /// - Parameters seconds: since the last picture; isStill: for people who asked for less motion.
    public mutating func step(_ seconds: Double, stage: Dictation.Stage, isStill: Bool = false) {
        age += seconds
        silence += seconds
        while age >= Self.each, !heard.isEmpty { (age, shown, silence) = (age - Self.each, heard.removeFirst(), 0) }
        // The time that nothing was heard in isn't owed to what comes next.
        if heard.isEmpty { age = min(age, Self.each) }
        // Nothing new came: what was heard last doesn't stay.
        if silence > 5 * Self.each { shown = [] }
        let isWriting = stage == .closing || stage == .writing
        writing = isWriting ? writing + seconds : 0
        if !stage.isSpeaking { (heard, shown) = ([], []) }
        let count = levels.count
        for at in 0..<count {
            let place = count > 1 ? Double(at) / Double(count - 1) : 0.5
            var wanted = shown.isEmpty ? 0 : shown[at]
            // One low hill goes from left to right while it writes.
            if isWriting { wanted = isStill ? 0.2 : Self.hill(at: place, after: writing) }
            levels[at] += (wanted - levels[at]) * (1 - exp(-seconds * (wanted > levels[at] ? 32 : 8.5)))
            if levels[at] >= tops[at] {
                (tops[at], waits[at]) = (levels[at], 0.22)
            } else if waits[at] > 0 {
                waits[at] -= seconds
            } else {
                tops[at] = max(levels[at], tops[at] - seconds * (isWriting ? 4 : 1.1))
            }
        }
    }

    private static func hill(at place: Double, after seconds: Double) -> Double {
        let middle = (seconds * 1.25).truncatingRemainder(dividingBy: 1.5) - 0.25
        return 0.5 * exp(-pow((place - middle) / 0.13, 2))
    }

    /// How much there is of a block, 0 to 1. The lowest is always there.
    /// - Parameter row: from the lowest.
    public func light(column: Int, row: Int, of rows: Int) -> Double {
        if row == 0 { return 1 }
        if Int((tops[column] * Double(rows)).rounded()) == row { return 0.95 }
        return min(max(levels[column] * Double(rows) - Double(row) + 0.35, Self.unlit), 1)
    }

    static let unlit = 0.09

    // MARK: Colors

    /// The colors from left to right, so that each can be seen on this board.
    public static func colors(_ stops: [Tint], count: Int, ink: Tint, on board: Tint) -> [Tint] {
        guard !stops.isEmpty else { return Array(repeating: ink, count: count) }
        // On a strong color, as Taffy's pink, light ones are clearer than dark ones too, whatever the letters are.
        let isDark = board.luminance < 0.4
        let vivid = stops.map(\.vividness)
        let strongest = stops[vivid.indices.max { vivid[$0] < vivid[$1] }!]
        let isPale = !isDark && vivid.min()! < 0.35
        // A white one would be gray among others, so it is nearly black.
        let most = isPale && strongest.vividness < 0.25 ? 0.05 : 0.34
        return (0..<count).map { at in
            let place = count > 1 ? Double(at) / Double(count - 1) * Double(stops.count - 1) : 0
            let first = min(Int(place), max(stops.count - 2, 0))
            var color = stops.count > 1 ? stops[first].mixed(with: stops[first + 1], place - Double(first)) : stops[0]
            if isPale, color.vividness < 0.5 { color = color.mixed(with: strongest.deep, 0.7) }
            var steps = 0
            while color.contrast(with: board) < 1.9 || !isDark && color.luminance > most, steps < 60 {
                color = color.mixed(with: isDark ? .white : Tint(0x1B1C1F), 0.04)
                steps += 1
            }
            return color
        }
    }
}

extension Tint {
    fileprivate var vividness: Double { max(red, green, blue) - min(red, green, blue) }

    /// Without most of the white that is in it.
    fileprivate var deep: Tint {
        let white = min(red, green, blue) * 0.8
        func part(_ value: Double) -> Double { min((value - white) * 1.15, 1) }
        return Tint(part(red), part(green), part(blue))
    }
}

extension Blocks {
    /// Shows this now, whatever was heard.
    public mutating func show(_ bands: [Double]) { (heard, shown, age, silence) = ([], bands, 0, 0) }

    /// Somebody who speaks and stops for breath, where there is no microphone.
    public static func example(at time: Double, count: Int) -> [Double] {
        let part = time.truncatingRemainder(dividingBy: 4.4)
        guard part < 3.5 else { return Array(repeating: 0, count: count) }
        let loud = 0.3 + 0.7 * pow(max(0, sin(part * .pi * 4.8)), 0.7) * (0.65 + 0.35 * sin(part * 5.3 + 1))
        return (0..<count).map { at in
            let place = Double(at) / Double(max(count - 1, 1))
            func bump(_ middle: Double, _ width: Double) -> Double { exp(-pow((place - middle) / width, 2)) }
            let voice = 0.22 + bump(0.18 + 0.13 * sin(time * 3.1), 0.17) + 0.8 * bump(0.52 + 0.22 * sin(time * 2.3 + 1), 0.15)
            return min(loud * (voice + 0.2 * (1 + sin(time * 23 + Double(at) * 2.4)) * (1 - place * 0.4)), 1)
        }
    }
}
