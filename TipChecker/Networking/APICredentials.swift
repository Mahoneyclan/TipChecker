// APICredentials.swift
// TipChecker · Networking
//
// Typed access to the provider credentials stored in the Keychain.

import Foundation

/// Typed accessor over `KeychainStore` for the PuntersEdge credentials. The
/// Settings view reads/writes through this; the API client reads through
/// this; nothing else touches Keychain keys directly.
///
/// Each read is a synchronous Keychain lookup.
enum APICredentials {
    /// Keychain account names.
    /// - Important: Stored identifiers — renaming one orphans the saved credential.
    private enum Key {
        static let puntersEdgeAPIKey = "puntersEdgeAPIKey"
        static let puntersEdgeAccountEmail = "puntersEdgeAccountEmail"

        /// Betfair sign-in items saved by builds before 2026-11-02, when
        /// Betfair was dropped. Kept only so they can be deleted.
        static let legacyBetfair = ["betfairAppKey", "betfairUsername", "betfairPassword"]

        static let current = [puntersEdgeAPIKey, puntersEdgeAccountEmail]
        static let all = current + legacyBetfair
    }

    /// PuntersEdge auth is a single `X-API-Key` header — the account
    /// email isn't sent on requests, it's stored only so the Settings
    /// screen can show which account the key belongs to.
    static var puntersEdgeAPIKey: String? { KeychainStore.read(forKey: Key.puntersEdgeAPIKey) }

    /// A short description of the saved PuntersEdge key (see `summary(ofKey:)`),
    /// or nil when no key is saved.
    static var puntersEdgeAPIKeySummary: String? {
        puntersEdgeAPIKey.map(summary(ofKey:))
    }

    /// Email of the PuntersEdge account the key belongs to; display only, never sent.
    static var puntersEdgeAccountEmail: String? { KeychainStore.read(forKey: Key.puntersEdgeAccountEmail) }

    /// A credential that can't be valid, found before anything is saved.
    enum ValidationError: Error, Equatable {
        /// A key is the same text twice in a row: pasted on top of itself.
        case keyPastedTwice
    }

    /// What saving one Settings field does to its Keychain item.
    enum Change: Equatable {
        /// Leave the saved value as it is.
        case keep
        /// Remove the saved value.
        case delete
        /// Replace the saved value with this one.
        case store(String)
    }

    /// Saves every credential from Settings.
    ///
    /// The key field starts empty, so an empty one keeps the saved key (see
    /// `change(forSecret:trimming:)`). The email is shown in full, so
    /// clearing it deletes it (see `change(forVisible:)`). Both are trimmed
    /// first (see `trimmed(_:)`).
    ///
    /// The key is checked first (see `validate(puntersEdgeAPIKey:)`), so a
    /// rejected key saves nothing.
    ///
    /// - Parameters:
    ///   - puntersEdgeAPIKey: PuntersEdge API key.
    ///   - puntersEdgeAccountEmail: PuntersEdge account email.
    /// - Throws: `ValidationError` if the key can't be valid;
    ///   `KeychainStore.KeychainError` if an item couldn't be saved or deleted.
    static func save(puntersEdgeAPIKey: String, puntersEdgeAccountEmail: String) throws {
        try validate(puntersEdgeAPIKey: puntersEdgeAPIKey)
        try apply(change(forSecret: puntersEdgeAPIKey, trimming: true), forKey: Key.puntersEdgeAPIKey)
        try apply(change(forVisible: puntersEdgeAccountEmail), forKey: Key.puntersEdgeAccountEmail)
    }

    /// The change for a secret field, which Settings shows empty.
    ///
    /// Why: a hidden field that already held the saved key made pasting
    /// unreliable — the paste could leave the old key in place unseen. Empty
    /// fields avoid that, so empty means "no new value", never "delete".
    /// Secrets are removed with Delete All My Data instead.
    ///
    /// - Parameters:
    ///   - typed: The text in the field.
    ///   - trimming: Whether to trim it first (false keeps the text exactly
    ///     as typed, for a secret that can contain real spaces).
    /// - Returns: `.keep` when there's nothing to save, otherwise `.store`.
    static func change(forSecret typed: String, trimming: Bool) -> Change {
        let value = trimming ? trimmed(typed) : typed
        return value.isEmpty ? .keep : .store(value)
    }

    /// The change for a field Settings shows in full (the email).
    ///
    /// - Parameter typed: The text in the field.
    /// - Returns: `.delete` when the field was cleared, otherwise `.store`
    ///   with the trimmed value.
    static func change(forVisible typed: String) -> Change {
        let value = trimmed(typed)
        return value.isEmpty ? .delete : .store(value)
    }

    /// Removes spaces and line breaks from both ends of a pasted value.
    ///
    /// Why: copying a key from a web console often picks up a trailing space
    /// or line break that can't be seen in a secure field, and the provider
    /// then rejects the key (HTTP 401).
    ///
    /// - Parameter value: The text from the Settings field.
    /// - Returns: The value without leading or trailing whitespace.
    static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Rejects keys that can't be valid, before anything is saved.
    ///
    /// Why: the key field hides its text, so pasting into a field that
    /// already holds the key can leave it twice in a row. The provider then
    /// rejects it with HTTP 401 and nothing on screen shows why.
    ///
    /// - Parameter puntersEdgeAPIKey: PuntersEdge API key, as typed.
    /// - Throws: `ValidationError.keyPastedTwice` if the key is its own text repeated.
    static func validate(puntersEdgeAPIKey: String) throws {
        if isRepeated(trimmed(puntersEdgeAPIKey)) {
            throw ValidationError.keyPastedTwice
        }
    }

    /// Whether the text is the same string twice in a row ("abcabc").
    ///
    /// - Parameter value: The text to check.
    /// - Returns: True if both halves are identical and not empty.
    static func isRepeated(_ value: String) -> Bool {
        guard value.count >= 2, value.count.isMultiple(of: 2) else { return false }
        let middle = value.index(value.startIndex, offsetBy: value.count / 2)
        return value[..<middle] == value[middle...]
    }

    /// Describes a key without showing it whole, e.g.
    /// "51 characters · pe_ab12c…xyz7890" (made-up key), so the owner can
    /// compare it with the provider's console.
    ///
    /// Security: at most the first 8 and last 7 characters (15) are shown,
    /// and only for keys of `minimumLengthForEnds` or more, so at least half
    /// of any key always stays hidden.
    ///
    /// - Parameter key: The saved key.
    /// - Returns: The length, plus the start and end for long enough keys.
    static func summary(ofKey key: String) -> String {
        let length = "\(key.count) characters"
        guard key.count >= minimumLengthForEnds else { return length }
        return "\(length) · \(key.prefix(8))…\(key.suffix(7))"
    }

    /// Shortest key whose ends `summary(ofKey:)` shows: twice the 15
    /// characters shown, so they are never more than half the key.
    static let minimumLengthForEnds = 30

    /// Re-saves every stored credential so items written by older builds pick
    /// up `KeychainStore.accessibility` (this-device-only). Idempotent and
    /// cheap, so it runs on every launch.
    ///
    /// Security: a failure is ignored on purpose — the item stays readable
    /// with its old setting, and the upgrade is retried on the next launch.
    static func upgradeStoredAccessibility() {
        for key in Key.current {
            guard let value = KeychainStore.read(forKey: key) else { continue }
            try? KeychainStore.save(value, forKey: key)
        }
    }

    /// Deletes every stored credential (old Betfair items included), for
    /// "Delete all my data" and for leftovers found on a fresh install.
    ///
    /// - Throws: `KeychainStore.KeychainError` if an item couldn't be deleted.
    static func deleteAll() throws {
        for key in Key.all {
            try KeychainStore.delete(forKey: key)
        }
    }

    /// Deletes the Betfair sign-in details saved by older builds.
    ///
    /// Security: TipChecker no longer uses Betfair (2026-11-02), so its
    /// password must not stay on the phone. Idempotent; runs on every launch.
    ///
    /// - Throws: `KeychainStore.KeychainError` if an item couldn't be deleted.
    static func deleteLegacyBetfairCredentials() throws {
        for key in Key.legacyBetfair {
            try KeychainStore.delete(forKey: key)
        }
    }

    private static func apply(_ change: Change, forKey key: String) throws {
        switch change {
        case .keep: return
        case .delete: try KeychainStore.delete(forKey: key)
        case .store(let value): try KeychainStore.save(value, forKey: key)
        }
    }
}
