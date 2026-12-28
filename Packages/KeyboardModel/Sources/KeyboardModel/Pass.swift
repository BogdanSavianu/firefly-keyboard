import Foundation

/// What somebody may use. Typing is free for good. One payment is for the looks, a subscription for dictation in the cloud and the looks with it, and
/// in the first days everything is free.
public struct Pass: Codable, Hashable, Sendable {
    /// Paid for once.
    public var ownsLooks: Bool
    public var isSubscribed: Bool
    /// The end of the first days.
    public var freeUntil: Date?

    public enum Part: Sendable {
        /// All looks but the free ones, artisan keys, and looks of one's own.
        case looks
        case cloud
    }

    public init(ownsLooks: Bool = false, isSubscribed: Bool = false, freeUntil: Date? = nil) {
        (self.ownsLooks, self.isSubscribed, self.freeUntil) = (ownsLooks, isSubscribed, freeUntil)
    }

    public static let freeDays = 7

    /// For somebody who begins now.
    public static func new(at date: Date = .now) -> Pass { Pass(freeUntil: date.addingTimeInterval(Double(freeDays) * 86400)) }

    public func isTrying(at date: Date = .now) -> Bool { freeUntil.map { date < $0 } ?? false }

    public func includes(_ part: Part, at date: Date = .now) -> Bool {
        if isSubscribed || isTrying(at: date) { return true }
        return part == .looks && ownsLooks
    }
}

extension Style {
    /// The looks that cost nothing, with their colors, keys and light to change.
    public static let free = [night, gelato]

    /// Whether it needs the payment. One's own does too: it may be a copy of any.
    public var isPaid: Bool { !Style.free.contains { $0.id == id } }
}

/// What is locked keeps its settings. They wait, and nothing has to be chosen again when it is unlocked.
extension Settings {
    /// The looks that are worn while the chosen ones are locked.
    public struct Worn: Codable, Hashable, Sendable {
        public var look: String
        public var lightLook: String?
    }

    public func isLocked(_ style: Style, at date: Date = .now) -> Bool { style.isPaid && !pass.includes(.looks, at: date) }

    private func isLocked(_ id: String?, _ date: Date) -> Bool { id.flatMap(style).map { isLocked($0, at: date) } ?? false }

    /// Whether a look that was chosen has to wait.
    private func waits(_ date: Date) -> Bool { isLocked(look, date) || isLocked(lightLook, date) }

    private func worn(_ date: Date) -> Worn {
        guard waits(date) else { return Worn(look: look, lightLook: lightLook) }
        return meanwhile ?? Worn(look: isLocked(look, date) ? Style.night.id : look, lightLook: isLocked(lightLook, date) ? nil : lightLook)
    }

    /// As the keyboard has them now: without what is locked. The other looks can still be seen in them, as they were left.
    public func inForce(at date: Date = .now) -> Settings {
        var shown = self
        if sharedArtisans != nil { for style in gallery { shown.keep(dressed(style)) } }
        if !pass.includes(.looks, at: date) {
            let worn = worn(date)
            (shown.look, shown.lightLook) = (worn.look, worn.lightLook)
            for var style in shown.styles where !style.isPaid && !style.artisans.isEmpty {
                style.artisans = [:]
                shown.keep(style)
            }
        }
        if !pass.includes(.cloud, at: date) { (shown.speechService, shown.cleansSpeech) = (.phone, false) }
        return shown
    }

    /// Wears a look. While another one is locked it is only worn meanwhile, and that one comes back when it is unlocked.
    public mutating func wear(look id: String, at date: Date = .now) {
        guard !isLocked(id, date) else { return }
        guard waits(date) else { return look = id }
        var worn = worn(date)
        worn.look = id
        meanwhile = worn
    }

    /// The same for light mode. Choosing the same one is no choice: it follows the next look again.
    public mutating func wear(lookInLight id: String, at date: Date = .now) {
        guard !isLocked(id, date) else { return }
        guard waits(date) else { return lookInLight = id }
        var worn = worn(date)
        worn.lightLook = id == worn.look ? nil : id
        meanwhile = worn
    }
}
