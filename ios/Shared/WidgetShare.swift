import Foundation
import PuzzleCore
import Security

/// The snapshot the app leaves for its widgets: one keychain item in the access group both are
/// signed with (the only entry of `keychain-access-groups`, so it is where new items go). A
/// keychain group, unlike an App Group, needs nothing registered by hand.
enum WidgetShare {
    private static var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword,
         kSecAttrService: "com.mohanpednekar.logiverse.widgets",
         kSecAttrAccount: "snapshot"]
    }

    /// False when the keychain refuses, as in an unsigned simulator build.
    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        // Lock Screen widgets draw while the phone is locked.
        let values: [CFString: Any] = [kSecValueData: data,
                                       kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(item.merging(values) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> WidgetSnapshot? {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
