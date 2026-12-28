import Foundation

/// A word between the app and the keyboard, while both are open. It carries nothing but its name.
public struct Announcement: Sendable {
    private let name: String
    private static var listeners: [String: () -> Void] = [:]

    /// The app asks whether our keyboard is the one that is open. It answers only from the field where people try it: any app could ask.
    public static let isAnybodyThere = Announcement(name: "dev.savianu.keyboard.isAnybodyThere")
    public static let here = Announcement(name: "dev.savianu.keyboard.here")

    init(name: String) { self.name = name }

    public func post() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }

    /// Each new listener takes the place of the one before.
    public func listen(_ heard: @escaping () -> Void) {
        let isListening = Self.listeners[name] != nil
        Self.listeners[name] = heard
        guard !isListening else { return }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, name, _, _ in
                guard let name = name?.rawValue as String? else { return }
                Task { @MainActor in Announcement.listeners[name]?() }
            }, name as CFString, nil, .deliverImmediately)
    }
}

/// Tells the keyboard that the app wrote new settings, so it changes while it is open.
public enum SettingsWatch {
    private static let written = Announcement(name: "dev.savianu.keyboard.settings")

    public static func post() { written.post() }
    public static func start(_ changed: @escaping () -> Void) { written.listen(changed) }
}
