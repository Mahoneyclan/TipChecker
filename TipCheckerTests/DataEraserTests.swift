// DataEraserTests.swift
// TipCheckerTests
//
// Tests for "Delete all my data" and fresh-install detection, using an
// in-memory store, stand-in closures and a throwaway UserDefaults suite.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Erase and install-tracking behaviour, without touching real app data.
@MainActor
struct DataEraserTests {
    @Test func eraseAllDeletesEveryRecordAndRunsEveryStep() async throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(TipRecord(raceId: "r1", raceName: "Race", track: "Randwick", raceDate: .now,
                                 bucketIdentifier: "handicapped|medium|mile", friendTipRunnerNumber: 1,
                                 friendTipRunnerName: "Runner", marketRankAtTip: 1, formRankAtTip: 1))
        context.insert(HistoricalRaceResult(raceDate: .now, track: "Randwick", raceName: "Race", raceType: .handicap,
                                            grade: .ungraded, distanceMetres: 1600, fieldSize: 10, winningMarketRank: 1))
        try context.save()

        var steps: [String] = []
        try await DataEraser.eraseAll(
            context: context,
            clearResultsCache: { steps.append("cache") },
            deleteStoreBackups: { steps.append("backups") },
            deleteCredentials: { steps.append("credentials") },
            resetPreferences: { steps.append("preferences") }
        )

        #expect(try context.fetchCount(FetchDescriptor<TipRecord>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<HistoricalRaceResult>()) == 0)
        #expect(steps == ["cache", "backups", "credentials", "preferences"])
    }

    @Test func freshInstallIsReportedOnceOnly() throws {
        let suite = "test.dataEraser.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(AppPreferences.consumeIsFreshInstall(defaults: defaults))
        #expect(!AppPreferences.consumeIsFreshInstall(defaults: defaults))
    }

    @Test func installFromAnOlderBuildIsNotFresh() throws {
        let suite = "test.dataEraser.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "SecretsSeeder.hasSeeded")

        #expect(!AppPreferences.consumeIsFreshInstall(defaults: defaults))
    }

    @Test func resetAllRemovesPreferencesButKeepsTheLaunchedFlag() throws {
        let suite = "test.dataEraser.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["Randwick"], forKey: "autoImport.trackWhitelist")
        defaults.set(48, forKey: "puntersEdge.horizonHours")
        defaults.set(true, forKey: "setup.dismissed")
        _ = AppPreferences.consumeIsFreshInstall(defaults: defaults)

        AppPreferences.resetAll(defaults: defaults)

        #expect(defaults.object(forKey: "autoImport.trackWhitelist") == nil)
        #expect(defaults.object(forKey: "puntersEdge.horizonHours") == nil)
        // So setup is offered again, as on a new install.
        #expect(defaults.object(forKey: "setup.dismissed") == nil)
        #expect(!AppPreferences.consumeIsFreshInstall(defaults: defaults))
    }
}
