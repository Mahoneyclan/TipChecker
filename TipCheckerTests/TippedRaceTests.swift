// TippedRaceTests.swift
// TipCheckerTests
//
// Tests for measuring every tip against the market: the starting-price
// safety net at settlement, and the top-up that collects odds and form
// for tipped races before they run.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// `TipRecord.applyResult`'s starting-price safety net and `TippedRaceRefresher`.
@MainActor
struct TippedRaceTests {
    /// A tip on runner 2 with nothing captured before the jump.
    private func uncapturedTip() -> TipRecord {
        TipRecord(
            raceId: "race", raceName: "R1", track: "Randwick", raceDate: TestData.raceDay, bucketIdentifier: "b",
            friendTipRunnerNumber: 2, friendTipRunnerName: "Runner 2", marketRankAtTip: nil, formRankAtTip: nil
        )
    }

    /// A settled race; runner 1 is the $2 favourite. `missingSP` drops one starter's price.
    private func settledRace(missingSP: Bool = false) -> Race {
        TestData.race(runners: [
            TestData.runner(1, odds: 2.0, position: 2, jockey: "J"),
            TestData.runner(2, odds: 4.0, position: 1, jockey: "J"),
            TestData.runner(3, odds: missingSP ? nil : 8.0, position: 3, jockey: "J"),
            TestData.runner(4, scratched: true),
        ])
    }

    @Test func aTipWithNoOddsCapturedIsMeasuredAtTheStartingPrice() throws {
        let tip = uncapturedTip()
        tip.applyResult(from: settledRace())

        #expect(tip.marketFromStartingPrice)
        #expect(tip.tipOddsAtTip == 4.0)
        #expect(tip.marketRankAtTip == 2)
        #expect(tip.marketFavouriteRunnerNumber == 1)
        #expect(tip.marketFavouriteWon == false)
        let chance = try #require(tip.tipMarketProbabilityAtTip)
        let book = 1 / 2.0 + 1 / 4.0 + 1 / 8.0
        #expect(abs(chance - (1 / 4.0) / book) < 0.000_1)
        #expect(tip.oddsSummary == "SP $4.00")
    }

    @Test func aHalfPricedFieldLeavesTheTipUnmeasuredRatherThanSkewed() {
        let tip = uncapturedTip()
        tip.applyResult(from: settledRace(missingSP: true))
        #expect(tip.isSettled)
        #expect(!tip.marketFromStartingPrice)
        #expect(tip.tipMarketProbabilityAtTip == nil)
    }

    @Test func oddsCapturedBeforeTheJumpAreNeverReplacedByTheStartingPrice() {
        let tip = uncapturedTip()
        tip.tipOddsAtTip = 5.5
        tip.tipMarketProbabilityAtTip = 0.17
        tip.marketFavouriteRunnerNumber = 3
        tip.applyResult(from: settledRace())
        #expect(tip.tipOddsAtTip == 5.5)
        #expect(tip.marketFavouriteRunnerNumber == 3)
        #expect(!tip.marketFromStartingPrice)
    }

    @Test func tippedRacesCollectTheirOddsAndFormWithoutBeingReopened() async throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let race = MockProviders.sampleMeeting.races[0] // starts in an hour
        let tipped = TipRecord(
            raceId: race.id, raceName: race.name, track: race.track, raceDate: race.startTime, bucketIdentifier: "b",
            friendTipRunnerNumber: 2, friendTipRunnerName: "Better Value", marketRankAtTip: nil, formRankAtTip: nil
        )
        let elsewhere = TipRecord(
            raceId: "gone", raceName: "R9", track: "Nowhere Downs", raceDate: race.startTime, bucketIdentifier: "b",
            friendTipRunnerNumber: 1, friendTipRunnerName: "Lost Horse", marketRankAtTip: nil, formRankAtTip: nil
        )
        context.insert(tipped)
        context.insert(elsewhere)
        try context.save()

        let summary = try #require(await TippedRaceRefresher.refreshUpcoming(
            environment: AppEnvironment(useMocks: true), into: context, force: true))

        #expect(summary.tipsChecked == 2)
        #expect(summary.tipsRefreshed == 1)   // its race isn't on the calendar
        #expect(summary.problem == nil)
        #expect(tipped.tipOddsAtTip == 4.8)
        #expect(tipped.marketRankAtTip == 2)
        #expect(tipped.formRankAtTip != nil)
        #expect(tipped.raceNumber == race.raceNumber)
        #expect(!tipped.marketFromStartingPrice)
        #expect(try context.fetch(FetchDescriptor<TipRecord>()).count == 2) // updated, not duplicated
    }

    @Test func aSecondPassWithinFifteenMinutesIsSkipped() async {
        let container = PersistenceController.makeInMemoryContainer()
        let environment = AppEnvironment(useMocks: true)
        let start = Date.now
        _ = await TippedRaceRefresher.refreshUpcoming(environment: environment, into: container.mainContext, now: start, force: true)
        let soon = await TippedRaceRefresher.refreshUpcoming(environment: environment, into: container.mainContext, now: start.addingTimeInterval(60))
        let later = await TippedRaceRefresher.refreshUpcoming(
            environment: environment, into: container.mainContext, now: start.addingTimeInterval(TippedRaceRefresher.minimumInterval + 1))
        #expect(soon == nil)
        #expect(later != nil)
    }
}
