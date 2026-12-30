// KeychainStoreTests.swift
// TipCheckerTests
//
// Tests for KeychainStore: save, overwrite, delete and the
// this-device-only accessibility setting; plus the checks and summary
// APICredentials applies to keys typed into Settings.

import Foundation
import Security
import Testing
@testable import TipChecker

/// Keychain round-trips on the test host's real Keychain. Each test uses its
/// own random account name and deletes it afterwards, so saved app
/// credentials are never touched.
@Suite(.serialized)
struct KeychainStoreTests {
    private let key = "test.keychainStore.\(UUID().uuidString)"

    @Test func saveOverwriteAndDeleteRoundTripOnThisDeviceOnly() throws {
        defer { try? KeychainStore.delete(forKey: key) }
        try KeychainStore.save("first", forKey: key)
        #expect(KeychainStore.read(forKey: key) == "first")
        #expect(storedAccessibility(forKey: key) == KeychainStore.accessibility as String)
        try KeychainStore.save("second", forKey: key)
        #expect(KeychainStore.read(forKey: key) == "second")
        try KeychainStore.delete(forKey: key)
        #expect(KeychainStore.read(forKey: key) == nil)
        try KeychainStore.delete(forKey: key) // a missing item is fine
    }

    @Test func pastedKeysLoseSurroundingSpacesAndLineBreaks() {
        #expect(APICredentials.trimmed("  abc-123\n") == "abc-123")
        #expect(APICredentials.trimmed("abc 123") == "abc 123")
        #expect(APICredentials.trimmed(" \n ").isEmpty)
    }

    @Test func keyPastedTwiceIsRecognisedAndRefusedBeforeSaving() {
        #expect(APICredentials.isRepeated("pe_abc123pe_abc123"))
        #expect(!APICredentials.isRepeated("pe_abc123"))
        #expect(!APICredentials.isRepeated("pe_abc123pe_abc124"))
        #expect(!APICredentials.isRepeated(""))
        #expect(throws: APICredentials.ValidationError.keyPastedTwice) {
            try APICredentials.validate(puntersEdgeAPIKey: "pe_abcpe_abc\n")
        }
        #expect(throws: Never.self) {
            try APICredentials.validate(puntersEdgeAPIKey: " pe_abc123\n")
        }
    }

    @Test func emptySecretFieldKeepsTheSavedValue() {
        #expect(APICredentials.change(forSecret: "", trimming: true) == .keep)
        #expect(APICredentials.change(forSecret: " \n", trimming: true) == .keep)
        #expect(APICredentials.change(forSecret: " pe_abc\n", trimming: true) == .store("pe_abc"))
        #expect(APICredentials.change(forSecret: " pass word ", trimming: false) == .store(" pass word "))
    }

    @Test func clearedVisibleFieldDeletesTheSavedValue() {
        #expect(APICredentials.change(forVisible: "  ") == .delete)
        #expect(APICredentials.change(forVisible: " me@example.com ") == .store("me@example.com"))
    }

    @Test func keySummaryShowsLengthStartAndEndButNeverHalfTheKey() {
        let key = "pe_ab12c" + String(repeating: "x", count: 36) + "xyz7890"
        #expect(APICredentials.summary(ofKey: key) == "51 characters · pe_ab12c…xyz7890")
        #expect(APICredentials.summary(ofKey: "short-key-12") == "12 characters")
        let shortest = String(repeating: "k", count: APICredentials.minimumLengthForEnds)
        #expect(APICredentials.summary(ofKey: String(shortest.dropLast())) == "29 characters")
        #expect(APICredentials.summary(ofKey: shortest).hasPrefix("30 characters · "))
    }

    /// Reads the item's `kSecAttrAccessible` attribute directly from Keychain Services.
    private func storedAccessibility(forKey key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.mahoney.TipChecker",
            kSecAttrAccount as String: key,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let attributes = result as? [String: Any] else { return nil }
        return attributes[kSecAttrAccessible as String] as? String
    }
}
