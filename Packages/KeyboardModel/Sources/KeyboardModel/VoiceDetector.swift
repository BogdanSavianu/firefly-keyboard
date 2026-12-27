import CoreML
import Foundation

/// Silero's small network, which tells a voice from a room, a street or a knock on the table. Nothing of the sound is kept.
public actor VoiceDetector {
    /// So many samples at a time, about a quarter of a second.
    public static let size = 4096
    public static let seconds = Double(size) / Double(Dictation.rate)
    private static let before = 64, memory = 128

    private let model: MLModel
    private var rest: [Int16] = []
    private var context = [Float](repeating: 0, count: before)
    /// The loudest so far. Somebody who whispers is turned up as far as `most`, and no further when the voice stops: a room isn't a voice.
    private var loudest: Float = 0
    private static let (loud, most) = (Float(0.3), Float(30))
    /// Quiet rooms stay below it, but a knock may not, and speech is far above (docs/decisions.md).
    private static let least = 0.4
    private var hidden: MLMultiArray?, cell: MLMultiArray?

    /// - Parameter file: the `.mlmodelc`.
    public init(_ file: URL) throws {
        let settings = MLModelConfiguration()
        // Too small to wake the neural engine for.
        settings.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: file, configuration: settings)
    }

    /// Somebody else may speak now.
    public func begin() { (rest, context, loudest, hidden, cell) = ([], [Float](repeating: 0, count: Self.before), 0, nil, nil) }

    /// How likely there was a voice in each part that is whole now, 0 to 1. What is left waits for more.
    public func hear(_ sound: [Int16]) throws -> [Double] {
        rest += sound
        var chances: [Double] = []
        while rest.count >= Self.size {
            chances.append(try autoreleasepool { try look(at: rest.prefix(Self.size).map { Float($0) / 32768 }) })
            rest.removeFirst(Self.size)
        }
        return chances
    }

    /// Whether anybody speaks in all of this. From the sound of an empty room the model for speech makes words that nobody said.
    /// What is being listened to goes on after it.
    public func hasVoice(in sound: ArraySlice<Int16>) throws -> Bool {
        let now = (rest, context, loudest, hidden, cell)
        defer { (rest, context, loudest, hidden, cell) = now }
        begin()
        for start in stride(from: sound.startIndex, to: sound.endIndex, by: Self.size) {
            let part = sound[start..<min(start + Self.size, sound.endIndex)]
            if try hear(part + [Int16](repeating: 0, count: Self.size - part.count)).contains(where: { $0 >= Self.least }) { return true }
        }
        return false
    }

    private func look(at sound: [Float]) throws -> Double {
        loudest = max(loudest, sound.lazy.map(abs).max() ?? 0)
        let gain = min(max(Self.loud / max(loudest, 1e-6), 1), Self.most)
        let part = sound.map { $0 * gain }
        let input = try Self.array(context + part)
        let said = try model.prediction(
            from: MLDictionaryFeatureProvider(dictionary: [
                "audio_input": input, "hidden_state": hidden ?? Self.array([Float](repeating: 0, count: Self.memory)),
                "cell_state": cell ?? Self.array([Float](repeating: 0, count: Self.memory)),
            ]))
        guard let chance = said.featureValue(for: "vad_output")?.multiArrayValue, let hidden = said.featureValue(for: "new_hidden_state")?.multiArrayValue,
            let cell = said.featureValue(for: "new_cell_state")?.multiArrayValue
        else { throw CocoaError(.featureUnsupported) }
        (self.hidden, self.cell, context) = (hidden, cell, Array(part.suffix(Self.before)))
        return chance[0].doubleValue
    }

    private static func array(_ values: [Float]) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: [1, NSNumber(value: values.count)], dataType: .float32)
        array.withUnsafeMutableBufferPointer(ofType: Float.self) { room, _ in _ = room.update(from: values) }
        return array
    }
}
