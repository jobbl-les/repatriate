import Foundation
import Security

/// Minimal wrapper around the iOS Keychain for storing small secrets.
///
/// Items are generic passwords scoped to this app, readable only while the
/// device is unlocked and never migrated to another device or backup.
enum KeychainStore {
    /// Keychain service name (the app's bundle identifier).
    private static let service = Bundle.main.bundleIdentifier ?? "com.jobbl.repatriate"

    /// Base query identifying one item by account name.
    /// - Parameter account: The item's account name.
    /// - Returns: Keychain query attributes.
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// Reads a stored string.
    /// - Parameter account: The item's account name.
    /// - Returns: The stored value, or `nil` if there is none.
    static func read(_ account: String) -> String? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Stores (or replaces) a string.
    /// - Parameters:
    ///   - value: The string to store.
    ///   - account: The item's account name.
    /// - Returns: `true` if the item was saved.
    @discardableResult
    static func save(_ value: String, account: String) -> Bool {
        delete(account)
        var item = query(account)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    /// Removes a stored item (no error if it does not exist).
    /// - Parameter account: The item's account name.
    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
