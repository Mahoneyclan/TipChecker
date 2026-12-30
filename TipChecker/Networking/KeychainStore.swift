// KeychainStore.swift
// TipChecker · Networking
//
// Minimal Keychain Services wrapper for saving, reading and deleting
// string credentials.

import Foundation
import Security

/// Small wrapper around Keychain Services for storing API credentials.
/// These are secrets, not preferences, so Keychain rather than
/// UserDefaults (unencrypted plist storage).
enum KeychainStore {
    /// A Keychain call failed with an unexpected status.
    enum KeychainError: Error, Equatable {
        /// The `OSStatus` Keychain Services returned.
        case unexpectedStatus(OSStatus)
    }

    /// Keychain service name shared by every item.
    /// - Important: Stored identifier — changing it orphans saved credentials.
    private static let service = "com.mahoney.TipChecker"

    /// Security: `AfterFirstUnlockThisDeviceOnly` keeps credentials out of
    /// backups restored to another device (they never leave this phone) while
    /// still allowing reads after the first unlock since boot.
    /// Computed rather than stored: `CFString` isn't `Sendable`.
    static var accessibility: CFString { kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly }

    /// Stores a value, replacing any existing one for the key.
    ///
    /// Updates in place when the item exists, so a failure never deletes the
    /// old value. Also (re)applies `accessibility`, which upgrades items saved
    /// by older builds.
    ///
    /// - Parameters:
    ///   - value: The secret to store (UTF-8).
    ///   - key: Account name, from `APICredentials`.
    /// - Throws: `KeychainError.unexpectedStatus` if the item couldn't be saved.
    static func save(_ value: String, forKey key: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: accessibility,
        ]
        let updateStatus = SecItemUpdate(baseQuery(forKey: key) as CFDictionary, attributes as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            let newItem = baseQuery(forKey: key).merging(attributes) { _, new in new }
            let addStatus = SecItemAdd(newItem as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError.unexpectedStatus(addStatus) }
        default:
            throw KeychainError.unexpectedStatus(updateStatus)
        }
    }

    /// - Parameter key: Account name.
    /// - Returns: The stored string, or nil if missing or unreadable.
    static func read(forKey key: String) -> String? {
        var query = baseQuery(forKey: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Removes the item for a key; succeeds if it doesn't exist.
    ///
    /// - Parameter key: Account name.
    /// - Throws: `KeychainError.unexpectedStatus` if the item couldn't be deleted.
    static func delete(forKey key: String) throws {
        let status = SecItemDelete(baseQuery(forKey: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private static func baseQuery(forKey key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
