import Foundation

/// Notices when somebody has stopped speaking, from how likely there is a voice in each part of the sound.
public struct Pause: Equatable, Sendable {
    /// So long after the last word it is over, in seconds. People stop for a breath or a thought, and that is shorter.
    public static let afterWords = 2.0
    /// After this it may be over, and what was said is read ahead: soon on the phone, and later where it is paid.
    public static let (short, shortInCloud) = (0.4, 0.9)
    /// So long somebody may think before the first word.
    public static let beforeWords = 6.0
    /// A voice begins above the first and lasts until it is below the second, so that a soft end of a word still counts.
    private static let (begins, ends) = (0.5, 0.35)

    /// Since the last word, or since the beginning.
    public private(set) var silence = 0.0
    public private(set) var hasWords = false
    private var isSpeaking = false

    public init() {}

    public func lasts(_ seconds: Double) -> Bool { hasWords && silence >= seconds }
    public var isOver: Bool { silence >= (hasWords ? Self.afterWords : Self.beforeWords) }

    public mutating func hear(_ chances: [Double], each seconds: Double = VoiceDetector.seconds) {
        for chance in chances {
            isSpeaking = chance > (isSpeaking ? Self.ends : Self.begins)
            if isSpeaking { (hasWords, silence) = (true, 0) } else { silence += seconds }
        }
    }
}
