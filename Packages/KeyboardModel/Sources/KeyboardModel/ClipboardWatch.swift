import Foundation

/// Decides what may be read from the phone's clipboard. iOS can take many seconds to say whether it changed, while it asks a Mac nearby, so an answer
/// may come when another field is open: what counts is every field since the question.
public struct ClipboardWatch: Sendable, Equatable {
    public enum Answer: Sendable, Equatable {
        case nothing
        /// It may come from a private field: it counts as seen and is never read.
        case skip
        case read
    }

    /// The clipboard's changes when the keyboard came, or when a private field was last looked at. Nil until iOS has said it once.
    private var before: Int?
    /// A private field was open since the last question, and since the one before it.
    private var isTainted = false
    private var wasTainted = false
    private var asked = 0.0
    /// The first answer counts as seen, whatever it is.
    private var skipsFirst: Bool
    /// An answer this fast says how it was when it was asked.
    private static let fast = 0.5

    public init(skipsFirst: Bool = false) { self.skipsFirst = skipsFirst }

    public var hasAnswer: Bool { before != nil }
    /// Something copied from a private field may not have been noticed yet.
    public var isUnsure: Bool { isTainted || wasTainted }

    public mutating func look(isPrivate: Bool) { if isPrivate { isTainted = true } }

    public mutating func ask(isPrivate: Bool, at time: Double) {
        look(isPrivate: isPrivate)
        (wasTainted, isTainted, asked) = (isTainted, isPrivate, time)
    }

    /// - Parameter seen: the last change that was looked at.
    public mutating func answer(_ count: Int, seen: Int?, isPrivate: Bool, at time: Double) -> Answer {
        look(isPrivate: isPrivate)
        let (isUnsure, last) = (isUnsure, before)
        wasTainted = false
        if skipsFirst || last == nil && isUnsure && time - asked > Self.fast {
            (skipsFirst, before) = (false, count)
            return .skip
        }
        if last == nil { before = count }
        guard count != seen else { return .nothing }
        guard isUnsure else { return .read }
        // What was copied before is only left for later.
        guard let last, count != last else { return .nothing }
        before = count
        return .skip
    }
}
