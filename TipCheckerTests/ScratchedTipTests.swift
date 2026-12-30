// ScratchedTipTests.swift
// TipCheckerTests
//
// Tests for scratched (void) tips: settlement and the Scoreboard counts.
// Settle Result's scratched rules are in SettleResultInputTests; the
// migrations in PlaceResultTests (V1 → latest) and TipMeasurementTests (V3 → V4).

import Foundation
import Testing
@testable import TipChecker

/// A scratched tip is void: recorded as such and left out of every strike rate.
struct ScratchedTipTests {
    private func record(tip: Int = 2, placings: [Int] = [], position: Int? = nil, scratched: Bool = false) -> TipRecord {
        let record = TipRecord(
            raceId: UUID().uuidString, raceName: "R1", track: "Randwick", raceDate: TestData.raceDay,
            bucketIdentifier: "b", friendTipRunnerNumber: tip, friendTipRunnerName: "Runner \(tip)",
            marketRankAtTip: 1, formRankAtTip: 1,
            marketFavouriteRunnerNumber: 1, formFavouriteRunnerNumber: 3,
            actualPlacings: placings
        )
        record.finishingPosition = position
        record.fieldSizeAtJump = 8
        record.tipScratched = scratched
        return record
    }

    @Test func settlingFromAResultWithTheTipScratchedMarksItVoid() {
        let saved = record(tip: 4)
        let race = TestData.race(runners: [
            TestData.runner(1, name: "Winner", position: 1, jockey: "J"),
            TestData.runner(2, name: "Second", position: 2, jockey: "J"),
            TestData.runner(3, name: "Third", position: 3, jockey: "J"),
            TestData.runner(4, name: "Runner 4", scratched: true),
        ])
        saved.applyResult(from: race)
        #expect(saved.isSettled)
        #expect(saved.tipScratched)
        #expect(saved.finishingPosition == nil)
    }

    @Test func scratchedTipsAreLeftOutOfEveryStrikeRate() {
        let stats = ScoreboardStats(records: [
            record(tip: 1, placings: [1, 2, 3], position: 1),           // tip and market fav won
            record(tip: 2, placings: [3, 1, 2], position: 3),           // form fav won, tip placed
            record(tip: 5, placings: [1, 2, 3], scratched: true),       // void
            record(tip: 6),                                             // not settled yet
        ])
        #expect(stats.counted == 2)
        #expect(stats.tipWins == 1)
        #expect(stats.tipPlaces == 2)
        #expect(stats.marketWins == 1)
        #expect(stats.marketEligible == 2)
        #expect(stats.formWins == 1)
        #expect(stats.scratched == 1)
    }
}
