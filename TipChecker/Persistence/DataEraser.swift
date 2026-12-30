// DataEraser.swift
// TipChecker · Persistence
//
// "Delete all my data": removes every tip, imported result, cached
// result, credential and preference the app stores.

import Foundation
import SwiftData

/// Erases everything the app stores on the device. The non-database steps
/// are passed in so tests can verify them without touching the real
/// Keychain or cache. Main-actor isolated because it uses a `ModelContext`.
@MainActor
enum DataEraser {
    /// Deletes all data, database first.
    ///
    /// Stops at the first failure, so later steps may not have run; calling
    /// it again is safe.
    ///
    /// - Parameters:
    ///   - context: Context for the SwiftData store; all `TipRecord`s and
    ///     `HistoricalRaceResult`s are deleted and the context saved.
    ///   - clearResultsCache: Empties the settled-results cache.
    ///   - deleteStoreBackups: Deletes Start Fresh backup folders, which
    ///     hold old tips too.
    ///   - deleteCredentials: Deletes every Keychain credential.
    ///   - resetPreferences: Removes stored preferences.
    /// - Throws: The SwiftData, file or Keychain error that stopped the erase.
    static func eraseAll(
        context: ModelContext,
        clearResultsCache: () async throws -> Void,
        deleteStoreBackups: () throws -> Void,
        deleteCredentials: () throws -> Void,
        resetPreferences: () -> Void
    ) async throws {
        try context.delete(model: TipRecord.self)
        try context.delete(model: HistoricalRaceResult.self)
        try context.save()
        try await clearResultsCache()
        try deleteStoreBackups()
        try deleteCredentials()
        resetPreferences()
    }
}
