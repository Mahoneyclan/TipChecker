// BaseRateStoreTests.swift
// TipCheckerTests
//
// Tests for BaseRateStore's per-bucket win-rate aggregation.

import Testing
@testable import TipChecker

/// Win-rate aggregation edge cases: unwon ranks and the per-runner "other" rate.
struct BaseRateStoreTests {
    /// Regression test for the bug where a tracked rank (1-4) with zero
    /// wins in the imported sample had no entry in `winRateByRank` and
    /// fell through to `otherWinRate` — reporting a double-digit win
    /// rate for a rank that actually won zero times in-sample.
    @Test func rankWithZeroWinsInSampleReportsZeroNotOtherRate() throws {
        let results = (1...20).map { index in
            // Every race's winner is rank 1 or rank 2 — rank 3 never wins.
            HistoricalRaceResult(
                raceDate: .now,
                track: "Test",
                raceName: "Race \(index)",
                raceType: .handicap,
                grade: .group1,
                distanceMetres: 1200,
                fieldSize: 12,
                winningMarketRank: index.isMultiple(of: 2) ? 1 : 2
            )
        }
        let baseRates = BaseRateStore.computeBaseRates(from: results)
        let bucketIdentifier = results[0].bucketIdentifier
        let baseRate = try #require(baseRates[bucketIdentifier])

        #expect(baseRate.winRate(forMarketRank: 3) == 0)
        #expect(baseRate.winRate(forMarketRank: 4) == 0)
    }

    /// Regression test: `otherWinRate` must be a per-runner rate (wins
    /// per untracked runner-slot), not wins-per-race — otherwise every
    /// rank-5+ runner in a race is credited with the *combined* chance
    /// of any of them winning, wildly overstating each one individually.
    @Test func otherWinRateIsPerRunnerNotPerRace() throws {
        // 20 races, 12 runners each (8 "other" runners per race: ranks
        // 5-12), and rank 5 specifically wins every single time.
        let results = (1...20).map { index in
            HistoricalRaceResult(
                raceDate: .now,
                track: "Test",
                raceName: "Race \(index)",
                raceType: .handicap,
                grade: .group1,
                distanceMetres: 1200,
                fieldSize: 12,
                winningMarketRank: 5
            )
        }
        let baseRates = BaseRateStore.computeBaseRates(from: results)
        let bucketIdentifier = results[0].bucketIdentifier
        let baseRate = try #require(baseRates[bucketIdentifier])

        // 20 wins across 20 races * 8 "other" slots per race = 160 slots.
        let expectedRate = 20.0 / 160.0
        #expect(abs(baseRate.winRate(forMarketRank: 9) - expectedRate) < 0.0001)
        // Must not be the old (wrong) per-race rate of 1.0.
        #expect(baseRate.winRate(forMarketRank: 9) < 1.0)
    }
}
