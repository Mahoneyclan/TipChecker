// SettingsModel.swift
// TipChecker · Views/Settings
//
// State and actions behind the Settings tab and its pages: saving credentials, the
// daily credit limit, the historical import, the results cache and Delete
// All My Data. The view
// only lays these out.

import Foundation
import Observation
import SwiftData

/// The credential operations Settings needs, behind a protocol so the
/// screen's rules can be tested without the Keychain.
protocol SettingsCredentialStore {
    /// Saved PuntersEdge account email, or nil.
    var puntersEdgeAccountEmail: String? { get }
    /// Length (and ends) of the saved PuntersEdge key, or nil when none is saved.
    var puntersEdgeAPIKeySummary: String? { get }

    /// Saves the fields as `APICredentials.save` does.
    ///
    /// - Throws: `APICredentials.ValidationError` for a rejected key, or a
    ///   Keychain error.
    func save(puntersEdgeAPIKey: String, puntersEdgeAccountEmail: String) throws

    /// Deletes every saved credential.
    ///
    /// - Throws: A Keychain error if an item couldn't be deleted.
    func deleteAll() throws
}

/// The real store: `APICredentials` (the Keychain).
struct KeychainSettingsCredentialStore: SettingsCredentialStore {
    /// See `APICredentials.puntersEdgeAccountEmail`.
    var puntersEdgeAccountEmail: String? { APICredentials.puntersEdgeAccountEmail }
    /// See `APICredentials.puntersEdgeAPIKeySummary`.
    var puntersEdgeAPIKeySummary: String? { APICredentials.puntersEdgeAPIKeySummary }

    /// Forwards to `APICredentials.save`.
    ///
    /// - Throws: Whatever `APICredentials.save` throws.
    func save(puntersEdgeAPIKey: String, puntersEdgeAccountEmail: String) throws {
        try APICredentials.save(puntersEdgeAPIKey: puntersEdgeAPIKey, puntersEdgeAccountEmail: puntersEdgeAccountEmail)
    }

    /// Forwards to `APICredentials.deleteAll`.
    ///
    /// - Throws: Whatever `APICredentials.deleteAll` throws.
    func deleteAll() throws {
        try APICredentials.deleteAll()
    }
}

/// Settings' state and actions. Main-actor isolated: all state is UI state.
@MainActor
@Observable
final class SettingsModel {
    // MARK: - Credentials

    /// PuntersEdge key field; starts empty (see `APICredentials.change(forSecret:trimming:)`).
    var puntersEdgeAPIKey = ""
    /// PuntersEdge account email field, shown in full.
    var puntersEdgeAccountEmail: String
    /// What's saved for the PuntersEdge key, or nil.
    private(set) var puntersEdgeAPIKeySummary: String?
    /// Why the last save was refused, shown under the Save button.
    private(set) var keyRejectedMessage: String?
    /// Confirmation after a successful save.
    private(set) var credentialsSavedMessage: String?
    /// Set when the Keychain write failed; drives an alert.
    var showSaveFailedAlert = false

    // MARK: - Other sections

    /// Tracks selected for the Races list and Auto-Import.
    private(set) var trackWhitelist: Set<String>
    /// True when the Races list shows every Australian course.
    private(set) var showAllTracks: Bool
    /// Last known PuntersEdge credits (from a response header); nil if unknown.
    private(set) var creditsRemaining: Int?
    /// The daily credit limit (see `PuntersEdgeDailyLimit`); change it with `setDailyLimit(_:)`.
    private(set) var dailyLimit: Int
    /// PuntersEdge credits the app has used today.
    private(set) var creditsUsedToday = 0
    /// How many historical races are stored.
    private(set) var importedRaceCount = 0
    /// Whether Auto-Import is running.
    private(set) var isAutoImporting = false
    /// "Scanning day N of M…" while Auto-Import runs.
    private(set) var autoImportProgress: String?
    /// The last Auto-Import's outcome.
    private(set) var autoImportSummary: String?
    /// Whether the results cache is being cleared.
    private(set) var isClearingResultsCache = false
    /// The last cache clear's outcome.
    private(set) var clearResultsCacheSummary: String?
    /// The last Delete All's outcome.
    private(set) var deleteAllSummary: String?

    /// How many past days Auto-Import scans.
    static let autoImportDays = 14
    /// The most one import can cost: a results look-up for each day not yet saved.
    static let autoImportMaximumCredits = autoImportDays * PuntersEdgeCredits.results

    private let credentials: SettingsCredentialStore

    /// Reads what's saved once, so the view doesn't re-read the Keychain on
    /// every redraw.
    ///
    /// - Parameter credentials: Where credentials are read and saved.
    init(credentials: SettingsCredentialStore = KeychainSettingsCredentialStore()) {
        self.credentials = credentials
        puntersEdgeAccountEmail = credentials.puntersEdgeAccountEmail ?? ""
        puntersEdgeAPIKeySummary = credentials.puntersEdgeAPIKeySummary
        trackWhitelist = AppPreferences.trackWhitelist
        showAllTracks = AppPreferences.showAllTracks
        creditsRemaining = AppPreferences.lastKnownPuntersEdgeCreditsRemaining
        dailyLimit = AppPreferences.puntersEdgeDailyLimit
        creditsUsedToday = PuntersEdgeDailyLimit.usedToday(AppPreferences.puntersEdgeUsage, now: .now)
    }

    // MARK: - Actions

    /// Saves the credential fields, then empties the secret ones.
    ///
    /// Side effects: writes the Keychain; sets one of the messages, or
    /// `showSaveFailedAlert`.
    /// - Returns: True when saved; the caller then reloads the providers.
    @discardableResult
    func saveCredentials() -> Bool {
        do {
            try credentials.save(puntersEdgeAPIKey: puntersEdgeAPIKey, puntersEdgeAccountEmail: puntersEdgeAccountEmail)
            credentialsSavedMessage = "Saved."
            keyRejectedMessage = nil
            clearSecretFields()
            return true
        } catch APICredentials.ValidationError.keyPastedTwice {
            credentialsSavedMessage = nil
            keyRejectedMessage = "Not saved: the key is in its field twice. Clear the field, then tap its Paste button once."
        } catch {
            credentialsSavedMessage = nil
            keyRejectedMessage = nil
            showSaveFailedAlert = true
        }
        return false
    }

    /// Turns one track on or off and saves the selection.
    ///
    /// - Parameters:
    ///   - track: The track name.
    ///   - isOn: Whether it's selected.
    func setTrack(_ track: String, isOn: Bool) {
        if isOn {
            trackWhitelist.insert(track)
        } else {
            trackWhitelist.remove(track)
        }
        AppPreferences.trackWhitelist = trackWhitelist
    }

    /// Turns Settings › Tracks' "All" switch on or off and saves it.
    ///
    /// - Parameter isOn: Whether every Australian course is shown.
    func setShowAllTracks(_ isOn: Bool) {
        showAllTracks = isOn
        AppPreferences.showAllTracks = isOn
    }

    /// Saves a new daily credit limit, kept within `PuntersEdgeDailyLimit.allowedRange`.
    ///
    /// - Parameter limit: The new limit.
    func setDailyLimit(_ limit: Int) {
        AppPreferences.puntersEdgeDailyLimit = limit
        dailyLimit = AppPreferences.puntersEdgeDailyLimit
    }

    /// Re-reads the values other screens can change: credits, the daily
    /// limit and today's use, and the imported-race count.
    ///
    /// - Parameter context: The store to count in.
    func refresh(in context: ModelContext) {
        creditsRemaining = AppPreferences.lastKnownPuntersEdgeCreditsRemaining
        dailyLimit = AppPreferences.puntersEdgeDailyLimit
        creditsUsedToday = PuntersEdgeDailyLimit.usedToday(AppPreferences.puntersEdgeUsage, now: .now)
        // A count, not a fetch: only the number is shown.
        importedRaceCount = (try? context.fetchCount(FetchDescriptor<HistoricalRaceResult>())) ?? 0
    }

    /// Imports the last `autoImportDays` days of results at the selected tracks.
    ///
    /// - Parameters:
    ///   - provider: Calendar provider; each uncached day costs credits.
    ///   - context: Where new rows are saved.
    func runAutoImport(provider: RaceCalendarProviding, into context: ModelContext) async {
        isAutoImporting = true
        autoImportProgress = "Starting…"
        defer {
            isAutoImporting = false
            autoImportProgress = nil
        }
        let summary = await HistoricalImportService.importFromCalendar(
            provider: provider,
            daysBack: Self.autoImportDays,
            trackWhitelist: trackWhitelist,
            into: context
        ) { [weak self] day, total in
            self?.autoImportProgress = "Scanning day \(day) of \(total)…"
        }
        autoImportSummary = summary.message
        refresh(in: context)
    }

    /// Clears every cached past date.
    ///
    /// - Parameter clearing: The cache; nothing happens without one.
    func clearResultsCache(using clearing: ResultsCacheClearing?) async {
        guard let clearing else { return }
        isClearingResultsCache = true
        defer { isClearingResultsCache = false }
        do {
            try await clearing.clearResultsCache()
            clearResultsCacheSummary = "Cleared. Past dates will re-fetch (and re-bill) the next time you view them."
        } catch {
            clearResultsCacheSummary = "Some cached dates couldn't be deleted. Try again."
        }
    }

    /// Deletes everything the app stores (see `DataEraser.eraseAll`), then
    /// resets the fields.
    ///
    /// - Parameters:
    ///   - context: The store to empty.
    ///   - clearing: The results cache, or nil to clear the default disk cache.
    func deleteAllData(context: ModelContext, clearing: ResultsCacheClearing?) async {
        do {
            try await DataEraser.eraseAll(
                context: context,
                clearResultsCache: {
                    if let clearing {
                        try await clearing.clearResultsCache()
                    } else {
                        try await ResultsDiskCache().clearAll()
                    }
                },
                deleteStoreBackups: { try PersistenceController.deleteStoreBackups() },
                deleteCredentials: credentials.deleteAll,
                resetPreferences: { AppPreferences.resetAll() }
            )
            puntersEdgeAccountEmail = ""
            clearSecretFields()
            trackWhitelist = AppPreferences.trackWhitelist
            showAllTracks = AppPreferences.showAllTracks
            refresh(in: context)
            deleteAllSummary = "Deleted. Close and reopen the app to finish."
        } catch {
            deleteAllSummary = "Some data couldn't be deleted. Try again, or delete and reinstall the app."
        }
    }

    /// Empties the secret fields and re-reads what's saved.
    private func clearSecretFields() {
        puntersEdgeAPIKey = ""
        puntersEdgeAPIKeySummary = credentials.puntersEdgeAPIKeySummary
    }
}
