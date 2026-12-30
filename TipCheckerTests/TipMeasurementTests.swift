// TipMeasurementTests.swift
// TipCheckerTests
//
// Tests for how tips are judged: re-entered tips, the favourites' results,
// expected wins from the odds, what's saved with a tip, and the
// V3 → V4 schema migration.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// The Scoreboard's counting rules added on 2026-11-01.
@MainActor
struct TipMeasurementTests {
    /// A settled tip on `TestData.raceDay` (in the past, so logged after the race).
    private func record(
        tip: Int = 2,
        placings: [Int] = [1, 2, 3],
        position: Int? = nil,
        probability: Double? = nil
    ) -> TipRecord {
        let record = TipRecord(
            raceId: UUID().uuidString, raceName: "R1", track: "Randwick", raceDate: TestData.raceDay,
            bucketIdentifier: "b", friendTipRunnerNumber: tip, friendTipRunnerName: "Runner \(tip)",
            marketRankAtTip: 1, formRankAtTip: 1,
            marketFavouriteRunnerNumber: 1, formFavouriteRunnerNumber: 3,
            actualPlacings: placings
        )
        record.finishingPosition = position
        record.fieldSizeAtJump = 8
        record.tipMarketProbabilityAtTip = probability
        return record
    }

    @Test func expectedWinsSumTheTipsChancesFromTheOdds() {
        let stats = ScoreboardStats(records: [
            record(tip: 1, position: 1, probability: 0.30),
            record(tip: 2, position: 2, probability: 0.20),
            record(tip: 4, position: 5),                         // no odds saved: not in expected wins
        ])
        #expect(stats.oddsEligible == 2)
        #expect(abs(stats.expectedWins - 0.50) < 0.000_1)
        #expect(stats.oddsWins == 1)
        #expect(ScoreboardView.expectedLine(stats) == "The market expected 0.5 wins from the 2 tips with odds saved. Your friend got 1: 0.5 more than expected.")
    }

    /// (Part, total, shown). Nothing to count shows a dash, not "0%".
    @Test(arguments: [(3, 10, "30%"), (2, 3, "67%"), (0, 4, "0%"), (0, 0, "—")])
    func winAndPlaceRatesShowAsWholePercentages(part: Int, total: Int, shown: String) {
        #expect(ScoreboardView.percent(part, of: total) == shown)
    }

    @Test func tooFewTipsToJudgeBelowThirty() {
        let few = ScoreboardStats(records: (0..<29).map { _ in record() })
        let enough = ScoreboardStats(records: (0..<30).map { _ in record() })
        #expect(few.tooFewToJudge)
        #expect(!enough.tooFewToJudge)
    }

    @Test func aScratchedFavouriteIsVoidNotALoss() {
        let saved = record(tip: 2, placings: [])
        saved.applyResult(from: TestData.race(runners: [
            TestData.runner(1, scratched: true),
            TestData.runner(2, position: 1, jockey: "J"),
            TestData.runner(3, position: 2, jockey: "J"),
        ]))
        #expect(saved.marketFavouriteScratched)
        #expect(saved.marketFavouriteWon == nil)
        #expect(saved.formFavouriteWon == false)
        let stats = ScoreboardStats(records: [saved])
        #expect(stats.marketEligible == 0)
        #expect(stats.formEligible == 1)
    }

    @Test func aFavouriteInADeadHeatForFirstWins() {
        let saved = record(tip: 2, placings: [])
        saved.applyResult(from: TestData.race(runners: [
            TestData.runner(2, position: 1, jockey: "J"),
            TestData.runner(1, position: 1, jockey: "J"),
            TestData.runner(3, position: 3, jockey: "J"),
        ]))
        #expect(saved.friendTipWon == true)
        #expect(saved.marketFavouriteWon == true)
    }

    @Test func aTypedResultGivesTheFavouritesTheirSlots() {
        let saved = record(tip: 2, placings: [])
        saved.applyManualResult(placings: [3, 1, 2], position: 3, scratched: false, fieldSize: 8)
        #expect(saved.marketFavouritePosition == 2)
        #expect(saved.formFavouriteWon == true)
        #expect(saved.resultSource == .manual)
    }

    @Test func aLoggedTipSavesItsOddsAsOneSet() async throws {
        let viewModel = RaceDetailViewModel(race: MockProviders.sampleMeeting.races[0])
        let container = PersistenceController.makeInMemoryContainer()
        await viewModel.load(
            marketProvider: MockMarketOddsProvider(),
            formProvider: MockFormDataProvider(), fieldProvider: MockRaceCalendarProvider(),
            modelContext: container.mainContext
        )
        viewModel.selectFriendTip(runnerNumber: 2)
        let saved = try #require(viewModel.makeTipRecord())
        #expect(saved.tipOddsAtTip == 4.8)
        #expect(saved.tipOddsSource == .puntersEdge)
        let chance = try #require(saved.tipMarketProbabilityAtTip)
        // The sample field's chances sum to 1 once the margin is removed.
        let book = [3.4, 4.8, 6.5, 15.0].map { 1 / $0 }.reduce(0, +)
        #expect(abs(chance - (1 / 4.8) / book) < 0.000_1)

        // Same tip, reopened before the start: the saved odds stay frozen.
        let reopened = try #require(viewModel.makeTipRecord())
        reopened.tipOddsAtTip = 9.0
        saved.merge(reopened, raceHasStarted: false)
        #expect(saved.tipOddsAtTip == 4.8)
    }

    /// Writes a record with the frozen V4 schema (what TestFlight build 4
    /// saved) to an on-disk store, then reopens it through the app's real
    /// schema + migration plan. The V1 test in PlaceResultTests covers the
    /// whole chain from the start.
    @Test func v4RecordsMigrateKeepingTheirOddsWithNoRaceNumber() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("v4.store")

        do {
            let v4Schema = Schema(versionedSchema: TipCheckerSchemaV4.self)
            let v4Container = try ModelContainer(for: v4Schema, configurations: [ModelConfiguration(schema: v4Schema, url: url)])
            let context = ModelContext(v4Container)
            let old = TipCheckerSchemaV4.TipRecord(
                raceId: "settled", raceName: "R5", track: "Rosehill", raceDate: .now.addingTimeInterval(3600),
                bucketIdentifier: "x", friendTipRunnerNumber: 7, friendTipRunnerName: "Transcend", actualPlacings: [7, 2, 4]
            )
            old.finishingPosition = 1
            old.tipOddsAtTip = 4.8
            old.tipOddsSourceRaw = "betfair"
            old.resultSourceRaw = "manual"
            context.insert(old)
            try context.save()
        }

        let schema = PersistenceController.schema
        let container = try ModelContainer(
            for: schema,
            migrationPlan: TipCheckerMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url)]
        )
        let migrated = try #require(try ModelContext(container).fetch(FetchDescriptor<TipRecord>()).first)
        #expect(migrated.friendTipWon == true)
        #expect(migrated.tipOddsAtTip == 4.8)
        #expect(migrated.tipOddsSource == .betfair) // older tips keep saying where their odds came from
        #expect(migrated.resultSource == .manual)
        #expect(migrated.raceNumber == nil)
        #expect(!migrated.marketFromStartingPrice)
    }
}
