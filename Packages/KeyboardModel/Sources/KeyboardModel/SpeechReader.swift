import Accelerate
import CoreML
import Foundation

/// Writes down what is said, on this phone: Parakeet Ultra by Moondream, made from NVIDIA's parakeet-tdt-0.6b-v3 and converted by FluidInference
/// (CC BY 4.0). How the four parts work together is as in Mobile Dive's `SpeechModel` (Apache 2.0). It reads files that lie here and never goes online.
public actor SpeechReader {
    public static let rate = 16_000.0
    /// It takes 15 seconds at a time, and says 1024 numbers about each 1280 samples.
    private static let window = 240_000, silence = 8000, step = 1280, width = 1024, nothing = 8192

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

    /// The words in 16 kHz sound. Longer sound is parted where it is quietest.
    public func words(in sound: [Int16]) throws -> String {
        var (rest, parts) = (sound[...], [String]())
        while rest.count >= Int(Self.rate / 10) {
            try Task.checkCancellation()
            // The end of the window stays silent: the last word is settled only after it.
            let most = Self.window - Self.silence
            let part = rest.prefix(rest.count <= most ? rest.count : Self.quietest(in: rest.prefix(most)))
            // What Core ML makes on the way would otherwise stay until the end.
            parts.append(try autoreleasepool { try read(part) })
            rest = rest.dropFirst(part.count)
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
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

    private func read(_ sound: ArraySlice<Int16>) throws -> String {
        let input = try MLMultiArray(shape: [1, NSNumber(value: Self.window)], dataType: .float32)
        input.withUnsafeMutableBufferPointer(ofType: Float.self) { room, _ in
            room.update(repeating: 0)
            _ = room.update(from: Self.floats(sound))
        }
        let length = min(Self.window, sound.count + Self.silence)
        let heard = try hearing.prediction(from: Self.pack(["audio_signal": input, "audio_length": Self.number(length, [1])]))
        let seen = try encoder.prediction(from: Self.pack(["mel": heard.array("mel"), "mel_length": heard.array("mel_length")]))
        let frames = try seen.array("encoder"), count = min(try seen.value("encoder_length"), length / Self.step + 1)
        let moment = try MLMultiArray(shape: [1, NSNumber(value: Self.width), 1], dataType: .float32)

        var (tokens, time, together) = ([Int](), 0, 0)
        var said = try remember(Self.nothing, after: nil)
        while time < count, tokens.count < 400 {
            try Task.checkCancellation()
            try Self.copy(frames, at: time, to: moment)
            let next = try joint.prediction(from: Self.pack(["encoder_step": moment, "decoder_step": said.array("decoder")]))
            let (token, skip) = (try next.value("token_id"), try next.value("duration"))
            if token == Self.nothing {
                (time, together) = (time + max(1, skip), 0)
                continue
            }
            tokens.append(token)
            said = try remember(token, after: said)
            // Two pieces may be said at one moment. More would never end.
            together = skip == 0 ? together + 1 : 0
            time += together > 1 ? 1 : skip
            if together > 1 { together = 0 }
        }
        return tokens.compactMap { pieces[$0] }.filter { !$0.hasPrefix("<") }.joined().replacingOccurrences(of: "▁", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// What it knows of what was said, with one more piece.
    private func remember(_ token: Int, after before: MLFeatureProvider?) throws -> MLFeatureProvider {
        func state(_ name: String) throws -> MLMultiArray {
            if let before { return try before.array(name) }
            let empty = try MLMultiArray(shape: [2, 1, 640], dataType: .float32)
            empty.withUnsafeMutableBufferPointer(ofType: Float.self) { room, _ in room.update(repeating: 0) }
            return empty
        }
        return try memory.prediction(
            from: Self.pack(["targets": Self.number(token, [1, 1]), "target_length": Self.number(1, [1]), "h_in": state("h_out"), "c_in": state("c_out")]))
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
