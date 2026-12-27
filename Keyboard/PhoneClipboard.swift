import QuartzCore
import UIKit

/// The phone's clipboard, never asked on the main thread. After somebody copied on a Mac nearby, iOS can take 5 to 15 seconds even to say how often it
/// changed (told by others, not measured here), and no key would work meanwhile.
nonisolated enum PhoneClipboard {
    struct Glance: Sendable {
        var changes: Int
        /// Password managers may mark what they copy. Only looked at when it changed.
        var isConcealed = false
    }

    enum Answer: Equatable, Sendable {
        case text(String, took: Double)
        /// Nothing that is text.
        case nothing
        case refused
        /// Something else was copied meanwhile.
        case changed
    }

    /// One question after another, in their order.
    private static let queue = DispatchQueue(label: "dev.savianu.keyboard.clipboard", qos: .userInitiated)

    static func look(since seen: Int?, _ answer: @escaping @MainActor @Sendable (Glance) -> Void) {
        queue.async {
            let board = UIPasteboard.general
            var glance = Glance(changes: board.changeCount)
            if glance.changes != seen { glance.isConcealed = board.types.contains { $0.localizedCaseInsensitiveContains("concealed") } }
            Task { @MainActor [glance] in answer(glance) }
        }
    }

    /// Reads what was copied last. iOS may ask first, and the keyboard goes on meanwhile.
    /// - Parameter changes: only if nothing else was copied since.
    static func read(at changes: Int? = nil, _ answer: @escaping @MainActor @Sendable (Answer) -> Void) {
        queue.async {
            let board = UIPasteboard.general
            guard changes == nil || board.changeCount == changes else {
                Task { @MainActor in answer(.changed) }
                return
            }
            let start = CACurrentMediaTime()
            // iOS answers on a thread of its own.
            let done: @Sendable (String?, (any Error)?) -> Void = { text, _ in
                let took = CACurrentMediaTime() - start
                // Every step may have taken seconds, and something else may be there now.
                let isSame = changes == nil || UIPasteboard.general.changeCount == changes
                let found = isSame ? text.map { Answer.text($0, took: took) } ?? .refused : .changed
                Task { @MainActor in answer(found) }
            }
            let providers = board.itemProviders
            if let words = providers.first(where: { $0.canLoadObject(ofClass: String.self) }) {
                _ = words.loadObject(ofClass: String.self) { @Sendable in done($0, $1) }
            } else if let link = providers.first(where: { $0.canLoadObject(ofClass: URL.self) }) {
                _ = link.loadObject(ofClass: URL.self) { @Sendable in done($0?.absoluteString, $1) }
            } else {
                Task { @MainActor in answer(.nothing) }
            }
        }
    }
}
