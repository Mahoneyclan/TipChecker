// MarketScoreEngineTests.swift
// TipCheckerTests
//
// Tests for MarketScoreEngine: margin-free ranking and tolerance of
// malformed feeds.

import Foundation
import Testing
@testable import TipChecker

/// Market ranking from prices, with the margin removed.
struct MarketScoreEngineTests {
    private func runner(_ number: Int, odds: Double, id: String? = nil) -> Runner {
        Runner(
            id: id ?? "race-\(number)",
            raceId: "race",
            number: number,
            name: "Runner \(number)",
            barrier: nil,
            jockey: nil,
            trainer: nil,
            scratched: false,
            market: MarketPrice(source: .betfair, winOdds: odds, placeOdds: nil, lastUpdated: .now),
            form: nil
        )
    }

    @Test func shortestPriceRanksFirstAndProbabilitiesSumToOne() {
        let scores = MarketScoreEngine.score(runners: [runner(1, odds: 5), runner(2, odds: 2), runner(3, odds: 10)])
        #expect(scores.first { $0.runnerId == "race-2" }?.marketRank == 1)
        #expect(scores.first { $0.runnerId == "race-3" }?.marketRank == 3)
        let total = scores.map(\.marketProbability).reduce(0, +)
        #expect(abs(total - 1) < 0.000_1)
    }

    @Test func duplicateRunnerIdDoesNotCrash() {
        let runners = [runner(1, odds: 3, id: "dup"), runner(1, odds: 4, id: "dup"), runner(2, odds: 2)]
        let scores = MarketScoreEngine.score(runners: runners)
        #expect(scores.count == 3)
        #expect(scores.filter { $0.runnerId == "dup" }.allSatisfy { $0.marketRank == 2 })
    }

    @Test func equalPricesRankByRunnerNumberEveryTime() {
        let runners = [runner(7, odds: 8), runner(3, odds: 8), runner(1, odds: 2), runner(12, odds: 8)]
        for _ in 0..<20 {
            let ranks = Dictionary(uniqueKeysWithValues: MarketScoreEngine.score(runners: runners).map { ($0.runnerId, $0.marketRank) })
            #expect(ranks == ["race-1": 1, "race-3": 2, "race-7": 3, "race-12": 4])
        }
    }
}
