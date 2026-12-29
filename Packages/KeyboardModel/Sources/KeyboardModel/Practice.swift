import Foundation

/// Four things that are worth trying once, in the keyboard itself. What is written in the field says which of them was done.
public struct Practice: Sendable {
    public enum Part: CaseIterable, Sendable { case correction, takingBack, cursor, number }

    /// What to write, and what becomes of its last word.
    public struct Example: Hashable, Sendable {
        public var text: String
        public var typed: String
        public var corrected: String
    }

    public let example: Example?
    public let parts: [Part]
    public private(set) var done: Set<Part> = []
    /// The space after the correction was deleted: what was typed is the first word above the keys then.
    public private(set) var offersTyped = false
    private var before = ""
    /// How many words there were when the last of them was corrected.
    private var corrected: Int?
    private var caret: String.Index?
    private var steps = 0

    public init(_ settings: Settings) {
        let example = settings.corrects ? Self.example(in: settings.languages) : nil
        self.example = example
        parts = Part.allCases.filter { part in
            switch part {
            case .correction, .takingBack: example != nil
            case .cursor: true
            case .number: settings.showsNumbersOnLetters
            }
        }
    }

    /// The first that wasn't done yet.
    public var next: Part? { parts.first { !done.contains($0) } }

    /// In English wherever that is on, as the app is. Without it "dont" would stay.
    static func example(in languages: [String]) -> Example? {
        if languages.contains("en") { return Example(text: "I dont", typed: "dont", corrected: "don't") }
        return languages.contains("ro") ? Example(text: "vreau sa", typed: "sa", corrected: "să") : nil
    }

    /// - Parameter caret: where it is, if that is known. It is only compared with the one before.
    public mutating func changed(_ text: String, caret: String.Index?) {
        defer { (before, self.caret) = (text, caret) }
        if text == before {
            // A finger on the space bar takes it letter by letter. A tap in the text is one step.
            guard let caret, let last = self.caret, caret != last else { return }
            steps += 1
            if steps >= 3 { done.insert(.cursor) }
            return
        }
        steps = 0
        if let example {
            let words = Self.words(text)
            offersTyped = words.last == example.corrected && text.last?.isLetter == true
            if words.last == example.corrected {
                done.insert(.correction)
                corrected = words.count
            } else if let corrected, words.count >= corrected {
                // The field may tell of it in steps: without the word, then letter by letter.
                let isBack = words.count == corrected && words.last == example.typed
                if isBack { done.insert(.takingBack) }
                if isBack || words.count > corrected || !example.typed.hasPrefix(words.last ?? "") { self.corrected = nil }
            }
        }
        if text.count(where: \.isNumber) > before.count(where: \.isNumber) { done.insert(.number) }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "'").split { !$0.isLetter && $0 != "'" }.map(String.init)
    }
}
