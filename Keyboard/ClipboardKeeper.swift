import KeyboardCore
import KeyboardModel
import KeyboardViews
import UIKit

/// Keeps what is copied, once that is switched on in the app. iOS tells no keyboard about a copy: while ours is open it asks every
/// second whether the clipboard changed, which is only a number, and reads it when it did. Of what was copied while it was closed,
/// it finds the last.
///
/// Until "Paste from Other Apps" is allowed for the app in Settings, iOS asks the person before each reading. Nobody wants that
/// question while typing, so until then the clipboard is read only when somebody opens it.
final class ClipboardKeeper {
    private var copy = KeptFile<Clipboard>.Copy(Clipboard())
    private var choice = ClipboardChoice()
    /// Counts up at each coming and going. An answer to a question from before is for nobody.
    private var visit = 0
    private var isThere = false
    private var watch = ClipboardWatch()
    private var isAsking = false
    /// Somebody opened the history, so iOS may ask them.
    private var mayAsk = false
    /// The last that may have come from a private field, for all keyboards of this process.
    private static var skipped: Int?
    /// Only the keyboard that came last looks. iOS may not say that another one went, and that one doesn't know which field is open now.
    private static weak var current: ClipboardKeeper?
    /// The last reading took as long as if iOS had asked somebody. A copy on a Mac nearby takes long too, so only the second one counts.
    private var wasSlow = false
    /// Of the field we were last told of. Nil when the keyboard has just come.
    private var wasPrivate: Bool?
    private var hasAccess = false
    private var isReading = false
    private var wasRefused = false
    private var timer: Timer?
    /// Whether the field is one from which nothing is kept, asked again each time.
    private var isPrivate: () -> Bool = { true }
    var changed: (Clips) -> Void = { _ in }

    private var clips: Clips {
        guard hasAccess else { return .needsAccess }
        guard choice.isOn else { return .isOff }
        return copy.value.items.isEmpty && wasRefused ? .refused : .items(copy.value.items)
    }

    /// The keyboard is there.
    func begin(_ choice: ClipboardChoice, hasAccess: Bool, isPrivate: @escaping () -> Bool) {
        end()
        (self.hasAccess, self.isPrivate, self.choice, isThere) = (hasAccess, isPrivate, choice, true)
        guard hasAccess else { return changed(clips) }
        let kept = Kept.clipboard.copy()
        guard choice.isOn else {
            // Switched off, nothing stays.
            if kept != nil { Kept.later { Kept.clipboard.delete() } }
            copy = .init(clears: choice.clears, Clipboard())
            return changed(clips)
        }
        var skipsFirst = false
        if let kept, kept.clears >= choice.clears {
            copy = kept
            copy.value.expire(choice)
            // It was closed in a private field, and iOS ended it before it could look.
            skipsFirst = copy.value.isUnsure == true
            if copy.value != kept.value { save() }
        } else {
            copy = .init(clears: choice.clears, Clipboard())
            // What was deleted in the app must not come back from the clipboard, where the last of it still is.
            skipsFirst = choice.clears > 0
        }
        watch = ClipboardWatch(skipsFirst: skipsFirst)
        (Self.current, wasPrivate) = (self, nil)
        changed(clips)
        fieldChanged()
        keepLooking()
    }

    /// Another field, or the same with other traits. A private one is noted in the file at once: iOS may end us before anything else is.
    func fieldChanged() {
        guard isThere, hasAccess, choice.isOn else { return }
        let now = isPrivate()
        guard now != wasPrivate else { return }
        wasPrivate = now
        if now, copy.value.isUnsure != true {
            copy.value.isUnsure = true
            save()
        }
        look()
    }

    /// Somebody opens the history.
    func open() {
        mayAsk = true
        look()
    }

    func end() {
        if isThere, hasAccess, choice.isOn, watch.isUnsure || isPrivate() {
            // What is copied while a private field is open came from it, and is never read. iOS may end us before it answers.
            copy.value.isUnsure = true
            save()
            let hadAnswer = watch.hasAnswer
            watch.ask(isPrivate: true, at: CACurrentMediaTime())
            PhoneClipboard.look(since: copy.value.seen) { [weak self, watch] glance in
                var watch = watch
                // Without an answer before it, nobody knows what was there when the field was opened.
                let answer = hadAnswer ? watch.answer(glance.changes, seen: nil, isPrivate: true, at: CACurrentMediaTime()) : .skip
                if answer == .skip { Self.skipped = glance.changes }
                guard let self else { return }
                if answer == .skip { copy.value.seen = glance.changes }
                copy.value.isUnsure = nil
                save()
            }
        }
        (isThere, isAsking, mayAsk) = (false, false, false)
        if Self.current === self { Self.current = nil }
        visit += 1
        timer?.invalidate()
        timer = nil
    }

    private func keepLooking() {
        guard isThere, hasAccess, choice.isOn, copy.value.isAllowed, timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func look() {
        guard isThere, hasAccess, choice.isOn, Self.current == nil || Self.current === self else { return }
        Self.current = self
        watch.look(isPrivate: isPrivate())
        // After a private field it is asked once more, also when nothing may be read yet: what is copied later is no secret.
        guard !isAsking, !isReading, mayAsk || copy.value.isAllowed || !watch.hasAnswer || watch.isUnsure && !isPrivate() else { return }
        isAsking = true
        watch.ask(isPrivate: isPrivate(), at: CACurrentMediaTime())
        PhoneClipboard.look(since: copy.value.seen) { [weak self, visit] in
            guard let self, visit == self.visit else { return }
            isAsking = false
            found($0)
        }
    }

    private func found(_ glance: PhoneClipboard.Glance) {
        let count = glance.changes
        let answer = watch.answer(
            count, seen: count == Self.skipped ? count : copy.value.seen, isPrivate: isPrivate(), at: CACurrentMediaTime())
        if answer == .skip || answer == .read && glance.isConcealed {
            Self.skipped = count
            copy.value.seen = count
            copy.value.isUnsure = watch.isUnsure || isPrivate() ? true : nil
            return save()
        }
        if copy.value.isUnsure == true, !watch.isUnsure, !isPrivate() {
            copy.value.isUnsure = nil
            save()
        }
        guard answer == .read, mayAsk || copy.value.isAllowed else { return }
        (isReading, mayAsk) = (true, false)
        PhoneClipboard.read(at: count) { [weak self, visit] answer in
            guard let self else { return }
            isReading = false
            // Whatever was deleted in the app since must not come back.
            guard answer != .changed, visit == self.visit else { return }
            wasRefused = answer == .refused
            // Not seen then: once pasting is allowed, this one is still there.
            if wasRefused { copy.value.isAllowed = false } else { copy.value.seen = count }
            if case .text(let text, let took) = answer {
                // Nobody answers a question this fast.
                let isSlow = took >= 0.5
                copy.value.isAllowed = !isSlow || copy.value.isAllowed && !wasSlow
                wasSlow = isSlow
                copy.value.keep(text, choice: choice)
            }
            copy.value.expire(choice)
            save()
            changed(clips)
            if copy.value.isAllowed {
                keepLooking()
            } else {
                timer?.invalidate()
                timer = nil
            }
        }
    }

    func setPinned(_ pinned: Bool, _ item: ClipboardHistory.Item) { change { $0.setPinned(pinned, item) } }
    func remove(_ item: ClipboardHistory.Item) { change { $0.remove(item) } }

    private func change(_ change: (inout Clipboard) -> Void) {
        change(&copy.value)
        save()
        changed(clips)
    }

    /// Not on the main thread, and never over what the app deleted meanwhile.
    private func save() {
        copy.saves += 1
        Kept.later { [weak self, mine = copy] in
            var mine = mine
            if let other = Kept.clipboard.copy() {
                guard other.clears <= mine.clears else { return }
                if !mine.obey(other).isEmpty { Task { @MainActor in self?.obey(other) } }
            }
            Kept.clipboard.write(mine)
        }
    }

    private func obey(_ other: KeptFile<Clipboard>.Copy) {
        copy.obey(other)
        changed(clips)
    }
}
