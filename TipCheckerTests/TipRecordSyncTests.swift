// TipRecordSyncTests.swift
// TipCheckerTests
//
// Tests for TipRecord.merge: the frozen "at tip" snapshot and tip changes.

import Foundation
import Testing
@testable import TipChecker

/// What a saved tip keeps, fills in or replaces when its race screen syncs again.
struct TipRecordSyncTests {
    private func record(
        tip: Int,
        marketRank: Int?,
        marketFavourite: Int?,
        placings: [Int] = [],
        position: Int? = nil,
        fieldSize: Int? = 8
    ) -> TipRecord {
        let record = TipRecord(
            raceId: "r1", raceName: "Race 1", track: "Randwick", raceDate: .now,
            bucketIdentifier: "b", friendTipRunnerNumber: tip, friendTipRunnerName: "Runner \(tip)",
            marketRankAtTip: marketRank, formRankAtTip: marketRank,
            marketFavouriteRunnerNumber: marketFavourite, formFavouriteRunnerNumber: marketFavourite,
            actualPlacings: placings
        )
        record.finishingPosition = position
        record.fieldSizeAtJump = fieldSize
        return record
    }

    @Test func reopeningWithTheSameTipKeepsTheSnapshot() {
        let saved = record(tip: 2, marketRank: 3, marketFavourite: 1)
        saved.merge(record(tip: 2, marketRank: 1, marketFavourite: 2), raceHasStarted: true)
        #expect(saved.marketRankAtTip == 3)
        #expect(saved.marketFavouriteRunnerNumber == 1)
    }

    @Test func reopeningWithNoOddsNeverWipesTheSnapshot() {
        let saved = record(tip: 2, marketRank: 3, marketFavourite: 1)
        saved.merge(record(tip: 2, marketRank: nil, marketFavourite: nil), raceHasStarted: false)
        #expect(saved.marketRankAtTip == 3)
        #expect(saved.marketFavouriteRunnerNumber == 1)
    }

    @Test func emptySnapshotFieldsFillInOnlyBeforeTheStart() {
        let early = record(tip: 2, marketRank: nil, marketFavourite: nil)
        early.merge(record(tip: 2, marketRank: 4, marketFavourite: 1), raceHasStarted: false)
        #expect(early.marketRankAtTip == 4)
        #expect(early.formFavouriteRunnerNumber == 1)

        let late = record(tip: 2, marketRank: nil, marketFavourite: nil)
        late.merge(record(tip: 2, marketRank: 4, marketFavourite: 1), raceHasStarted: true)
        #expect(late.marketRankAtTip == nil)
    }

    @Test func aNewTipTakesANewSnapshot() {
        let saved = record(tip: 2, marketRank: 3, marketFavourite: 1)
        saved.merge(record(tip: 5, marketRank: 6, marketFavourite: 1), raceHasStarted: true)
        #expect(saved.friendTipRunnerNumber == 5)
        #expect(saved.friendTipRunnerName == "Runner 5")
        #expect(saved.marketRankAtTip == 6)
    }

    @Test func changingTheTipOnAHandSettledRaceUsesTheNewTipsPlace() {
        let saved = record(tip: 2, marketRank: 3, marketFavourite: 1, placings: [7, 2, 5], position: 2)
        saved.merge(record(tip: 5, marketRank: 6, marketFavourite: 1), raceHasStarted: true)
        #expect(saved.finishingPosition == 3)

        saved.merge(record(tip: 9, marketRank: 8, marketFavourite: 1), raceHasStarted: true)
        #expect(saved.finishingPosition == nil) // not in the top three: unknown, not the old place
        #expect(saved.friendTipWon == false)
    }

    @Test func aSettledResultOnTheScreenReplacesTheStoredOne() {
        let saved = record(tip: 2, marketRank: 3, marketFavourite: 1)
        saved.merge(record(tip: 2, marketRank: 1, marketFavourite: 2, placings: [2, 4, 1], position: 1), raceHasStarted: true)
        #expect(saved.actualPlacings == [2, 4, 1])
        #expect(saved.friendTipWon == true)
        #expect(saved.marketRankAtTip == 3) // still frozen
    }

    @Test func fieldSizeFollowsScratchingsOnlyUntilSettled() {
        let live = record(tip: 2, marketRank: 3, marketFavourite: 1, fieldSize: 10)
        live.merge(record(tip: 2, marketRank: 3, marketFavourite: 1, fieldSize: 9), raceHasStarted: false)
        #expect(live.fieldSizeAtJump == 9)

        let settled = record(tip: 2, marketRank: 3, marketFavourite: 1, placings: [1, 2, 3], fieldSize: 9)
        settled.merge(record(tip: 2, marketRank: 3, marketFavourite: 1, fieldSize: 4), raceHasStarted: true)
        #expect(settled.fieldSizeAtJump == 9)
    }

    // MARK: - Finding a race's saved record

    private func logged(raceId: String = "live-7", track: String = "Randwick", horse: String = "Better Value") -> TipRecord {
        TipRecord(
            raceId: raceId, raceName: "R1", track: track, raceDate: TestData.raceDay,
            bucketIdentifier: "b", friendTipRunnerNumber: 2, friendTipRunnerName: horse,
            marketRankAtTip: 1, formRankAtTip: 1
        )
    }

    private func resultsVersion(track: String = "Randwick", date: Date = TestData.raceDay) -> Race {
        TestData.race(id: "results-7", track: track, date: date, runners: [
            TestData.runner(1, name: "Fast Lane", position: 2),
            TestData.runner(2, name: "BETTER VALUE", position: 1),
        ])
    }

    @Test func theResultsVersionOfALoggedRaceIsRecognised() {
        #expect(logged().isLogged(for: resultsVersion()))
        #expect(logged(raceId: "results-7", horse: "Someone Else").isLogged(for: resultsVersion()))
    }

    @Test func anotherRaceAtTheSameMeetingIsNotMistakenForIt() {
        #expect(!logged(horse: "Not In This Race").isLogged(for: resultsVersion()))
    }

    /// A horse runs at most once a day, so its name finds its race even where
    /// the feeds spell the venue differently ("Royal Randwick" on the card).
    @Test func theTippedHorseFindsItsRaceWhateverTheVenueIsCalled() {
        #expect(logged(track: "Royal Randwick").isLogged(for: resultsVersion()))
    }

    @Test func theSameHorseOnAnotherDayIsADifferentRace() {
        let nextWeek = TestData.raceDay.addingTimeInterval(7 * 24 * 3600)
        #expect(!logged().isLogged(for: resultsVersion(date: nextWeek)))
    }
}
