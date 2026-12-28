import Foundation
import KeyboardModel
import KeyboardViews

/// Whether the keyboard was turned on in the phone's settings.
enum Setup {
    /// Now or before.
    static var isDone: Bool {
        // It writes this file itself, so then it was opened before.
        keyboards.hasFirefly || Kept.health.written != nil
    }

    /// Whether it is on now. It may have been and was turned off since.
    static var isOn: Bool { keyboards.all.isEmpty ? isDone : keyboards.hasFirefly }

    /// iOS keeps the list where any app can read it. Empty if it doesn't.
    static var keyboards: PhoneKeyboards {
        PhoneKeyboards(UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [], app: Bundle.main.bundleIdentifier ?? "dev.savianu.keyboard")
    }

    /// Until ours is the keyboard that is open. iOS doesn't tell an app which one is, but ours answers.
    /// - Parameter isMissing: called again and again once it took too long.
    /// - Returns: false if nobody waits any more.
    static func waitForFirefly(isMissing: () -> Void) async -> Bool {
        var asked = 0
        var isHere = false
        Announcement.here.listen { isHere = true }
        defer { Announcement.here.listen {} }
        while !isHere {
            Announcement.isAnybodyThere.post()
            guard (try? await Task.sleep(for: .seconds(0.4))) != nil else { return false }
            asked += 1
            if !isHere, asked >= 5 { isMissing() }
        }
        return true
    }
}
