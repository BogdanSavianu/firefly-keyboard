import Foundation

/// The keyboards that are on in the iPhone's Settings, in their order. The globe goes from each to the next, and from the last to the first.
public struct PhoneKeyboards: Hashable, Sendable {
    public struct Keyboard: Hashable, Identifiable, Sendable {
        public enum Kind: Sendable { case firefly, emoji, apple, other }

        public var id: String
        public var kind: Kind

        /// Nil for another company's: iOS doesn't tell its name.
        public var name: String? {
            switch kind {
            case .firefly: "Firefly"
            case .emoji: String(localized: "Emoji")
            case .apple: Locale.current.localizedString(forIdentifier: String(id.prefix { $0 != "@" }))
            case .other: nil
            }
        }
    }

    public private(set) var all: [Keyboard]

    /// - Parameters:
    ///   - names: as iOS keeps them, "en_US@sw=QWERTY;hw=Automatic". An app that is no keyboard may read them too.
    ///   - app: our identifier, with which that of our keyboard begins.
    public init(_ names: [String], app: String) {
        all = names.map { name in
            let kind: Keyboard.Kind = name.hasPrefix(app + ".") ? .firefly : name.hasPrefix("emoji") ? .emoji : name.contains("@") ? .apple : .other
            return Keyboard(id: name, kind: kind)
        }
    }

    public var hasFirefly: Bool { all.contains { $0.kind == .firefly } }

    /// How Apple's stickers, which only its Emoji keyboard has, are reached from ours.
    public enum Stickers: Sendable {
        /// Emoji is not among them.
        case missing
        /// It is, and the list of keyboards has to be opened for it.
        case listed
        /// It comes right after ours, so one tap goes there.
        case next
    }

    public var stickers: Stickers {
        guard let emoji = all.firstIndex(where: { $0.kind == .emoji }) else { return .missing }
        return all.firstIndex { $0.kind == .firefly }.map { ($0 + 1) % all.count } == emoji ? .next : .listed
    }

    /// iOS puts a new keyboard at the end. With ours there, Emoji only has to be added.
    public var needsOnlyEmoji: Bool { stickers == .missing && all.last?.kind == .firefly }

    /// With Emoji right after ours, both added where they are missing: how the list should be.
    public var arranged: PhoneKeyboards {
        var arranged = self
        if !hasFirefly { arranged.all.append(Keyboard(id: "firefly", kind: .firefly)) }
        guard arranged.stickers != .next else { return arranged }
        let emoji = all.first { $0.kind == .emoji } ?? Keyboard(id: "emoji", kind: .emoji)
        arranged.all.removeAll { $0.kind == .emoji }
        arranged.all.insert(emoji, at: arranged.all.firstIndex { $0.kind == .firefly }! + 1)
        return arranged
    }

    /// Apple's Emoji has a key for letters. It comes back to ours only if none of Apple's own are on.
    public var comesBack: Bool { !all.contains { $0.kind == .apple } }
}
