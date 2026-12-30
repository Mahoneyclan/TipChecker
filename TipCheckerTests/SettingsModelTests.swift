// SettingsModelTests.swift
// TipCheckerTests
//
// Tests for the Settings tab's rules: saving credentials, the messages it
// shows, the imported-race count, Auto-Import and track selection. Uses a
// fake credential store, so the Keychain is never touched.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Settings' save, import and track rules.
@MainActor
struct SettingsModelTests {
    @Test func startsWithVisibleFieldsFilledAndSecretFieldsEmpty() {
        let store = FakeCredentialStore(email: "me@example.com", keySummary: "51 characters")
        let model = SettingsModel(credentials: store)
        #expect(model.puntersEdgeAccountEmail == "me@example.com")
        #expect(model.puntersEdgeAPIKey.isEmpty)
        #expect(model.puntersEdgeAPIKeySummary == "51 characters")
    }

    @Test func aSuccessfulSaveEmptiesTheSecretFieldsAndShowsWhatIsSaved() {
        let store = FakeCredentialStore()
        let model = SettingsModel(credentials: store)
        model.puntersEdgeAPIKey = "pe_new"
        #expect(model.saveCredentials())

        #expect(store.savedPuntersEdgeKey == "pe_new")
        #expect(model.puntersEdgeAPIKey.isEmpty)
        #expect(model.puntersEdgeAPIKeySummary == "6 characters")
        #expect(model.credentialsSavedMessage != nil)
        #expect(model.keyRejectedMessage == nil)
    }

    @Test func aKeyPastedTwiceIsRefusedWithAMessageAndTheFieldIsKept() {
        let store = FakeCredentialStore(saveError: APICredentials.ValidationError.keyPastedTwice)
        let model = SettingsModel(credentials: store)
        model.puntersEdgeAPIKey = "pe_abcpe_abc"
        #expect(!model.saveCredentials())

        #expect(model.keyRejectedMessage?.contains("Paste button") == true)
        #expect(model.credentialsSavedMessage == nil)
        #expect(model.puntersEdgeAPIKey == "pe_abcpe_abc")
        #expect(!model.showSaveFailedAlert)
    }

    @Test func aKeychainFailureShowsTheAlert() {
        let store = FakeCredentialStore(saveError: KeychainStore.KeychainError.unexpectedStatus(-25300))
        let model = SettingsModel(credentials: store)
        model.saveCredentials()
        #expect(model.showSaveFailedAlert)
        #expect(model.credentialsSavedMessage == nil)
    }

    @Test func refreshCountsImportedRaces() throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(HistoricalRaceResult(
            raceDate: .now, track: "Randwick", raceName: "R1", raceType: .handicap, grade: .ungraded,
            distanceMetres: 1200, fieldSize: 8, winningMarketRank: 1, sourceNote: "test"))
        try context.save()

        let model = SettingsModel(credentials: FakeCredentialStore())
        model.refresh(in: context)
        #expect(model.importedRaceCount == 1)
    }

    @Test func autoImportReportsItsResultAndUpdatesTheCount() async {
        let original = AppPreferences.trackWhitelist
        defer { AppPreferences.trackWhitelist = original }
        AppPreferences.trackWhitelist = ["Randwick"]
        let container = PersistenceController.makeInMemoryContainer()
        let yesterday = AUCalendar.calendar.date(byAdding: .day, value: -1, to: AUCalendar.sydneyNoon(for: .now)) ?? .now
        let race = TestData.race(track: "Randwick", distance: 1200, date: yesterday, runners: [
            TestData.runner(1, name: "Fast Lane", odds: 3.0, position: 1),
            TestData.runner(2, name: "Better Value", odds: 2.0, position: 2),
        ])
        let provider = FakeCalendarProvider(meetings: [Meeting(id: "m", track: "Randwick", state: nil, country: "AU", date: yesterday, races: [race])])

        let model = SettingsModel(credentials: FakeCredentialStore())
        await model.runAutoImport(provider: provider, into: container.mainContext)

        #expect(model.autoImportSummary?.hasPrefix("Scanned 14 days: imported 1 race") == true)
        #expect(model.importedRaceCount == 1)
        #expect(!model.isAutoImporting)
        #expect(provider.requestedDays.count == SettingsModel.autoImportDays)
    }

    @Test func togglingATrackSavesTheSelection() {
        let original = AppPreferences.trackWhitelist
        defer { AppPreferences.trackWhitelist = original }
        let track = AppPreferences.selectableTracks[0]

        let model = SettingsModel(credentials: FakeCredentialStore())
        model.setTrack(track, isOn: false)
        #expect(!AppPreferences.trackWhitelist.contains(track))
        model.setTrack(track, isOn: true)
        #expect(AppPreferences.trackWhitelist.contains(track))
        #expect(model.trackWhitelist == AppPreferences.trackWhitelist)
    }

    @Test func theDailyLimitIsSavedAndKeptInRange() {
        let original = AppPreferences.puntersEdgeDailyLimit
        defer { AppPreferences.puntersEdgeDailyLimit = original }

        let model = SettingsModel(credentials: FakeCredentialStore())
        model.setDailyLimit(150)
        #expect(model.dailyLimit == 150)
        #expect(AppPreferences.puntersEdgeDailyLimit == 150)
        model.setDailyLimit(10_000)
        #expect(model.dailyLimit == PuntersEdgeDailyLimit.allowedRange.upperBound)
    }
}

/// An in-memory `SettingsCredentialStore` that applies the real save rules
/// (`APICredentials.change`) without the Keychain.
private final class FakeCredentialStore: SettingsCredentialStore {
    var puntersEdgeAccountEmail: String?
    var puntersEdgeAPIKeySummary: String?
    private(set) var savedPuntersEdgeKey: String?
    private let saveError: Error?

    init(email: String? = nil, keySummary: String? = nil, saveError: Error? = nil) {
        puntersEdgeAccountEmail = email
        puntersEdgeAPIKeySummary = keySummary
        self.saveError = saveError
    }

    func save(puntersEdgeAPIKey: String, puntersEdgeAccountEmail: String) throws {
        if let saveError { throw saveError }
        try APICredentials.validate(puntersEdgeAPIKey: puntersEdgeAPIKey)
        if case .store(let key) = APICredentials.change(forSecret: puntersEdgeAPIKey, trimming: true) {
            savedPuntersEdgeKey = key
            puntersEdgeAPIKeySummary = APICredentials.summary(ofKey: key)
        }
    }

    func deleteAll() throws {}
}
