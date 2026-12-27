import Accelerate
import CoreML
import Foundation
import KeyboardCore

/// Writes down what is said, on this phone: Parakeet Ultra by Moondream, made from NVIDIA's parakeet-tdt-0.6b-v3 and converted by FluidInference
/// (CC BY 4.0). How the four parts work together is as in Mobile Dive's `SpeechModel` (Apache 2.0). It reads files that lie here and never goes online.
public actor SpeechReader {
    public static let rate = 16_000.0
    /// It takes 15 seconds at a time, and says 1024 numbers about each 1280 samples.
    private static let window = 240_000, silence = 8000, step = 1280, width = 1024
    /// The piece for no word at all.
    static let nothing = 8192

    /// Of the voices that come with the keyboard, among 1.
    private static let loudness: Float = 0.1
    /// Between the voice and the sound, in samples.
    private static let gap = 6400
    /// How many readings are followed at once.
    private static let most = 8
    /// How much the words count beside the sound, and what each word is given, so that few long ones aren't better than many. Then what a letter
    /// is given among readings that began otherwise, what an empty one costs, and ln P of a number, which the words don't know. All tuned on
    /// recordings (docs/decisions.md).
    private static let (share, each, letter, unsaid, number) = (0.35, 0.6, 0.6, 10.0, -6.0)

    private let hearing: MLModel, encoder: MLModel, memory: MLModel, joint: MLModel
    private let pieces: [Int: String]

    /// - Parameter usesChip: on the Neural Engine, whose memory isn't counted as the keyboard's.
    public init(_ folder: URL, usesChip: Bool = true) async throws {
        let units = usesChip ? MLComputeUnits.cpuAndNeuralEngine : .cpuAndGPU
        hearing = try await Self.open("Preprocessor", in: folder, .cpuOnly)
        encoder = try await Self.open("Encoder", in: folder, units)
        memory = try await Self.open("Decoder", in: folder, units)
        joint = try await Self.open("JointDecisionv3", in: folder, units)
        let known = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: folder.appending(path: "parakeet_vocab.json")))
        pieces = Dictionary(uniqueKeysWithValues: known.compactMap { number, piece in Int(number).map { ($0, piece) } })
    }

    private static func open(_ name: String, in folder: URL, _ units: MLComputeUnits) async throws -> sending MLModel {
        let ways = MLModelConfiguration()
        ways.computeUnits = units
        // Each part takes seconds the first time, and nobody may be waiting any more.
        try Task.checkCancellation()
        return try await MLModel.load(contentsOf: folder.appending(path: name + ".mlmodelc"), configuration: ways)
    }

    /// What is listened for. In a few words the model can't tell which of its languages it hears, so it is told in three ways.
    public struct Expected: Sendable {
        /// Only pieces with letters of these languages are written.
        let letters: Set<Character>
        /// Which words are likely.
        let words: SpokenWords?
        /// Somebody saying a sentence in each language, heard before the sound.
        let voices: [[Int16]]

        /// - Parameter voices: a folder with a file of 16-bit sound at 16 kHz for each language.
        public init(languages: [String], words: SpokenWords?, voices: URL?) {
            letters = Set("abcdefghijklmnopqrstuvwxyz").union(languages.compactMap(KeyboardLanguage.named).flatMap(\.ownLetters))
            self.words = words
            self.voices = languages.compactMap { language in
                (voices?.appending(path: language + ".pcm")).flatMap { try? Data(contentsOf: $0) }?
                    .withUnsafeBytes { $0.bindMemory(to: Int16.self).map(Int16.init(littleEndian:)) }
            }
        }

        /// Signs and digits belong to every language.
        func allows(_ piece: String) -> Bool { piece.lowercased().allSatisfy { !$0.isLetter || letters.contains($0) } }
    }

    /// The words in 16 kHz sound. Longer sound is parted where it is quietest.
    /// - Parameter detector: tells which parts nobody speaks in. Turned up, the silence after the last word would become a word too.
    public func words(in sound: [Int16], expected: Expected, detector: VoiceDetector?) async throws -> String {
        var (rest, parts, context) = (sound[...], [String](), SpokenWords.context(of: ""))
        let allowed = Set(pieces.filter { expected.allows($0.value) }.keys)
        while rest.count >= Int(Self.rate / 10) {
            try Task.checkCancellation()
            // The end of the window stays silent: the last word is settled only after it.
            let most = Self.window - Self.silence
            let taken = rest.prefix(rest.count <= most ? rest.count : Self.quietest(in: rest.prefix(most)))
            rest = rest.dropFirst(taken.count)
            if await (try? detector?.hasVoice(in: taken)) == false { continue }
            let part = Self.evened(taken)
            // After a voice in another language the model says nothing at all, and is sure of that. So it also listens without one, and among all
            // these readings each letter counts. A long sentence tells its language by itself, and has no room for a voice before it.
            let voices = [[]] + expected.voices.filter { $0.count + Self.gap + part.count <= most }
            // What Core ML makes on the way would otherwise stay until the end.
            let readings = try voices.map { voice in try autoreleasepool { try read(part, after: voice, allowed, expected.words, context) } }
            let said = readings.max { $0.worth < $1.worth }.map(text(of:)) ?? ""
            if !said.isEmpty {
                parts.append(said)
                context = SpokenWords.context(of: parts.joined(separator: " "))
            }
        }
        return parts.joined(separator: " ")
    }

    /// As loud as the voices that are put before it. Beside a loud voice the model hears a quiet one badly: at a thirtieth it got four times as many
    /// words of short phrases wrong, and at a hundredth twelve times as many.
    static func evened(_ sound: ArraySlice<Int16>) -> [Int16] {
        let gain = gain(for: sound)
        return sound.map { louder($0, gain) }
    }

    static func louder(_ part: Int16, _ gain: Float) -> Int16 { Int16(max(-32768, min(32767, Float(part) * gain))) }

    /// How much louder that is.
    static func gain(for sound: ArraySlice<Int16>) -> Float {
        let size = 400
        let parts = stride(from: sound.startIndex, through: sound.endIndex - size, by: size)
        // A fifth of a second is as loud or louder, so a knock on the phone doesn't count.
        let loud = parts.map { vDSP.rootMeanSquare(floats(sound[$0..<($0 + size)])) }.sorted(by: >).dropFirst(7).first ?? 0
        return loud > 0 ? min(loudness / loud, 300) : 1
    }

    /// Where to part it, in its last five seconds.
    private static func quietest(in sound: ArraySlice<Int16>) -> Int {
        let size = 1600
        func loudness(_ at: Int) -> Float { vDSP.rootMeanSquare(Self.floats(sound[(sound.startIndex + at)..<(sound.startIndex + at + size)])) }
        let places = stride(from: max(sound.count - 80_000, 0), through: sound.count - size, by: size / 2)
        return places.min { loudness($0) < loudness($1) }.map { $0 + size / 2 } ?? sound.count
    }

    private static func floats(_ sound: ArraySlice<Int16>) -> [Float] {
        vDSP.multiply(1 / 32768, vDSP.integerToFloatingPoint(sound, floatingPointType: Float.self))
    }

    /// One way to read the sound so far.
    private struct Reading {
        var tokens: [Int] = []
        /// Where in the sound it is, and how many pieces it has said there.
        var time = 0, together = 0
        /// ln P of the sound, and of the words that are finished.
        var sound = 0.0, words = 0.0
        /// The words before, and the one that is still being said.
        var context: [String]
        var word = "", isName = false
        var memory: Memory
        var score: Double { sound + words }
        var isEmpty = true, letters = 0
        /// Beside a reading that began otherwise. That there was nothing has to be clear: noise is never as much like a word as this.
        var worth: Double { score + (isEmpty ? -SpeechReader.unsaid : SpeechReader.letter * Double(letters)) }
    }

    /// What the model knows of what was said. It is asked for only when a reading goes on from there.
    private final class Memory {
        let token: Int
        let before: MLFeatureProvider?
        var after: MLFeatureProvider?
        init(_ token: Int, after before: MLFeatureProvider?) { (self.token, self.before) = (token, before) }
    }

    /// The sound as the model sees it: what it heard at each moment, and how many there are.
    private func see(_ sound: [Int16]) throws -> (frames: MLMultiArray, count: Int) {
        let input = try MLMultiArray(shape: [1, NSNumber(value: Self.window)], dataType: .float32)
        input.withUnsafeMutableBufferPointer(ofType: Float.self) { room, _ in
            room.update(repeating: 0)
            _ = room.update(from: Self.floats(sound[...]))
        }
        let length = min(Self.window, sound.count + Self.silence)
        let heard = try hearing.prediction(from: Self.pack(["audio_signal": input, "audio_length": Self.number(length, [1])]))
        let seen = try encoder.prediction(from: Self.pack(["mel": heard.array("mel"), "mel_length": heard.array("mel_length")]))
        return (try seen.array("encoder"), min(try seen.value("encoder_length"), length / Self.step + 1))
    }

    /// The likeliest reading. Several are followed at once, since a word only shows at its end whether it is one.
    private func read(_ sound: [Int16], after voice: [Int16], _ allowed: Set<Int>, _ words: SpokenWords?, _ context: [String]) throws -> Reading {
        let first = voice.isEmpty ? 0 : (voice.count + Self.gap) / Self.step
        let (frames, count) = try see(voice + [Int16](repeating: 0, count: first * Self.step - voice.count) + sound)
        let moment = try MLMultiArray(shape: [1, NSNumber(value: Self.width), 1], dataType: .float32)
        var readings = [Reading(time: first, context: context, memory: Memory(Self.nothing, after: nil))]
        var known: [[String]: [Bool: Double]] = [:]
        /// ln P of a word here. The same ones are asked for again and again.
        func likelihood(_ word: String, _ context: [String], _ isName: Bool) -> Double {
            guard let words else { return 0 }
            let key: [String] = context.suffix(5) + [word]
            if let value = known[key]?[isName] { return value }
            let value = word.contains(where: \.isNumber) ? Self.number : words.likelihood(of: word, after: context, isName: isName)
            known[key, default: [:]][isName] = value
            return value
        }
        func finish(_ reading: inout Reading, with mark: Character? = nil) {
            let word = reading.word.trimmingCharacters(in: ["'"])
            if !word.isEmpty {
                if words != nil { reading.words += Self.share * likelihood(word, reading.context, reading.isName) + Self.each }
                reading.isEmpty = false
                reading.context.append(word + (mark == "-" ? "-" : ""))
            }
            if let mark, ".!?…".contains(mark), reading.context.last != "" { reading.context.append("") }
            reading.word = ""
        }
        while let time = readings.lazy.map(\.time).min(), time < count {
            try Task.checkCancellation()
            try Self.copy(frames, at: time, to: moment)
            var next: [Reading] = []
            func add(_ reading: Reading) {
                // Two ways to the same pieces are one reading.
                if let same = next.firstIndex(where: { $0.time == reading.time && $0.tokens == reading.tokens }) {
                    let (one, two) = (max(next[same].sound, reading.sound), min(next[same].sound, reading.sound))
                    next[same].sound = one + log1p(exp(two - one))
                } else {
                    next.append(reading)
                }
            }
            for reading in readings {
                guard reading.time == time else {
                    add(reading)
                    continue
                }
                let said = try remember(reading.memory)
                let guess = try joint.prediction(from: Self.pack(["encoder_step": moment, "decoder_step": said.array("decoder")]))
                let skip = try guess.value("duration")
                for (token, likely) in try Self.guesses(guess, allowed, within: reading.tokens.isEmpty ? 16 : 9) {
                    var new = reading
                    new.sound += likely
                    if token == Self.nothing {
                        (new.time, new.together) = (time + max(1, skip), 0)
                    } else {
                        new.tokens.append(token)
                        new.memory = Memory(token, after: said)
                        // Two pieces may be said at one moment. More would never end.
                        new.together = skip == 0 ? reading.together + 1 : 0
                        new.time += new.together > 1 ? 1 : skip
                        if new.together > 1 { new.together = 0 }
                        for character in pieces[token] ?? "" {
                            if character.isLetter || character.isNumber || character == "'" || character == "’" {
                                // A capital inside a sentence.
                                if new.word.isEmpty { new.isName = character.isUppercase && new.context.last.map { $0 != "" } == true }
                                new.word += character == "’" ? "'" : character.lowercased()
                                new.letters += 1
                            } else {
                                finish(&new, with: character)
                            }
                        }
                    }
                    add(new)
                }
            }
            readings = Array(next.sorted { $0.score > $1.score }.prefix(Self.most))
        }
        for at in readings.indices { finish(&readings[at]) }
        return readings.max { $0.worth < $1.worth }!
    }

    private func text(of reading: Reading) -> String {
        guard !reading.isEmpty else { return "" }
        return reading.tokens.compactMap { pieces[$0] }.filter { !$0.hasPrefix("<") }.joined().replacingOccurrences(of: "▁", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// What was said here, as the model has it, and the likeliest of what is allowed.
    private static func guesses(_ said: MLFeatureProvider, _ allowed: Set<Int>, within: Double) throws -> [(token: Int, likely: Double)] {
        let (tokens, scores) = (try said.array("top_k_ids"), try said.array("top_k_logits"))
        // The model gives the best one's share among all, and only the scores of the others.
        let first = log(max(try said.array("token_prob")[0].doubleValue, 1e-6))
        return guesses((0..<tokens.count).map { (tokens[$0].intValue, scores[$0].doubleValue) }, first: first, allowed, within: within)
    }

    /// As ln P, without what is hopeless beside the best. That nothing was said here is always among them: where the model is sure of a letter from
    /// another language there would be no way on.
    static func guesses(_ scores: [(token: Int, score: Double)], first: Double, _ allowed: Set<Int>, within: Double) -> [(token: Int, likely: Double)] {
        guard let best = scores.first?.score else { return [(nothing, first)] }
        var guesses = scores.map { ($0.token, $0.score - best + first) }.filter { $0.1 > first - within && (allowed.contains($0.0) || $0.0 == nothing) }
        if !guesses.contains(where: { $0.0 == nothing }) { guesses.append((nothing, first - within)) }
        return guesses
    }

    private func remember(_ memory: Memory) throws -> MLFeatureProvider {
        if let after = memory.after { return after }
        func state(_ name: String) throws -> MLMultiArray {
            if let before = memory.before { return try before.array(name) }
            let empty = try MLMultiArray(shape: [2, 1, 640], dataType: .float32)
            empty.withUnsafeMutableBufferPointer(ofType: Float.self) { room, _ in room.update(repeating: 0) }
            return empty
        }
        let after = try self.memory.prediction(
            from: Self.pack([
                "targets": Self.number(memory.token, [1, 1]), "target_length": Self.number(1, [1]), "h_in": state("h_out"), "c_in": state("c_out"),
            ]))
        memory.after = after
        return after
    }

    private static func copy(_ frames: MLMultiArray, at time: Int, to moment: MLMultiArray) throws {
        guard frames.dataType == .float32, frames.shape.count == 3, frames.shape[1].intValue == width, time < frames.shape[2].intValue
        else { throw CocoaError(.coderInvalidValue) }
        // The Neural Engine may leave gaps between the rows.
        let (across, along) = (frames.strides[1].intValue, frames.strides[2].intValue)
        frames.withUnsafeBufferPointer(ofType: Float.self) { from in
            moment.withUnsafeMutableBufferPointer(ofType: Float.self) { to, strides in
                for number in 0..<width { to[number * strides[1]] = from[number * across + time * along] }
            }
        }
    }

    private static func number(_ value: Int, _ shape: [NSNumber]) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: shape, dataType: .int32)
        array[0] = NSNumber(value: value)
        return array
    }

    private static func pack(_ parts: [String: MLMultiArray]) throws -> MLFeatureProvider { try MLDictionaryFeatureProvider(dictionary: parts) }
}

extension MLFeatureProvider {
    fileprivate func array(_ name: String) throws -> MLMultiArray {
        guard let array = featureValue(for: name)?.multiArrayValue else { throw CocoaError(.coderValueNotFound) }
        return array
    }
    fileprivate func value(_ name: String) throws -> Int { try array(name)[0].intValue }
}
