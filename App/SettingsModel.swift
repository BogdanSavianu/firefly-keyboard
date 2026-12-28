import KeyboardModel
import KeyboardViews
import SwiftUI

/// The settings as the app shows them. Each change is written where the keyboard reads it.
@Observable final class SettingsModel {
    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            isShared = Shared.settings.write(settings)
            SettingsWatch.post()
        }
    }
    /// False when the shared folder can't be opened: the keyboard then keeps its own defaults.
    private(set) var isShared = Shared.folder != nil

    /// As the keyboard has them: without what is locked. To show, and `settings` to change.
    var inForce: Settings { settings.inForce() }

    init() { settings = Shared.settings.read() ?? Settings() }
}
