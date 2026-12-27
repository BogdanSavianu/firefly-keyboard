import KeyboardModel
import UIKit

/// What is forgotten counts as gone wherever it lies: the keyboard may have a copy the app can't reach, and begins anew when these go up.
extension SettingsModel {
    func forgetEverything() {
        settings.learningClears = Settings.nextClear(after: settings.learningClears)
        settings.logClears = Settings.nextClear(after: settings.logClears)
        settings.emojiClears += 1
        Kept.memory.delete()
        Kept.log.delete()
        forgetKey()
        emptyClipboard()
    }

    /// Without it nothing can go to the cloud.
    func forgetKey() {
        ServiceKey.delete()
        settings.speechService = .phone
        settings.cleansSpeech = false
    }

    func emptyClipboard() {
        let isAllowed = Kept.clipboard.read()?.isAllowed ?? false
        settings.clipboard.clears = Settings.nextClear(after: settings.clipboard.clears)
        Kept.clipboard.delete()
        guard settings.clipboard.isOn else { return }
        // The last text is still on the phone's clipboard and must not come back. Whether iOS asks first is worth knowing still.
        var empty = Clipboard()
        (empty.isUnsure, empty.isAllowed) = (true, isAllowed)
        Kept.clipboard.write(.init(clears: settings.clipboard.clears, empty))
        // Which one that is can take iOS seconds to say. Until then the keyboard takes the first it finds for it.
        Task.detached { [clears = settings.clipboard.clears, empty] in
            let count = UIPasteboard.general.changeCount
            guard var copy = Kept.clipboard.copy(), copy.clears == clears, copy.value == empty else { return }
            (copy.value.seen, copy.value.isUnsure) = (count, nil)
            Kept.clipboard.write(copy)
        }
    }
}
