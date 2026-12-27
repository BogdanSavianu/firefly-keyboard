import Foundation
import KeyboardModel

/// Whether the keyboard was turned on in the phone's settings.
enum Setup {
    static var isDone: Bool {
        // It writes this file itself, so then it was opened before.
        keyboards.hasFirefly || Kept.health.written != nil
    }

    /// iOS keeps the list where any app can read it. Empty if it doesn't.
    static var keyboards: PhoneKeyboards {
        PhoneKeyboards(UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [], app: Bundle.main.bundleIdentifier ?? "dev.savianu.keyboard")
    }
}
