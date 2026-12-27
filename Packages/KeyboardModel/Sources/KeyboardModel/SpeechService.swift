import Foundation
import Security

/// Who writes down what is said.
public enum SpeechService: String, Codable, CaseIterable, Sendable {
    case phone, elevenLabs

    public var title: String {
        switch self {
        case .phone: "This phone"
        case .elevenLabs: "ElevenLabs"
        }
    }
}

/// Somebody's own key for a service in the cloud, from any `ElevenLabs.Seller`. It lies in the phone's keychain, where the app and the keyboard can read it, and in no backup.
public enum ServiceKey {
    private static var place: [CFString: Any]? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String, !group.isEmpty else { return nil }
        return [
            kSecClass: kSecClassGenericPassword, kSecAttrService: "dev.savianu.keyboard.elevenlabs", kSecAttrAccount: "key", kSecAttrAccessGroup: group,
            kSecUseDataProtectionKeychain: true,
        ]
    }

    public static func read() -> String? {
        guard var query = place else { return nil }
        query[kSecReturnData] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// - Returns: whether it is there now.
    public static func write(_ key: String) -> Bool {
        guard var query = place else { return false }
        delete()
        query[kSecValueData] = Data(key.utf8)
        query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    public static func delete() { if let place { SecItemDelete(place as CFDictionary) } }
}
