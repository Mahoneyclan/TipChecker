// MarketScoreEngine.swift
// TipChecker · Scoring
//
// Ranks runners on market price, with the bookmaker margin removed.

import Foundation

/// One runner's market rank and win chance.
struct MarketScore: Identifiable, Hashable {
    /// `Identifiable` conformance: the runner's id.
    var id: String { runnerId }
    /// The scored runner.
    let runnerId: String
    /// 1-based rank by price (1 = the market favourite the Scoreboard
    /// compares against). Shown as "Market #" and saved with a tip.
    let marketRank: Int
    /// Win chance (0–1) from the price, with the margin removed. Saved with
    /// a tip; the Scoreboard sums it into "expected wins".
    let marketProbability: Double
}

/// Turns market odds into a rank and a margin-free win chance per runner.
/// Price only: nothing is blended in, so "Market" always means what the
/// market says.
enum MarketScoreEngine {
    /// Scores every priced, non-scratched runner.
    ///
    /// - Parameter runners: The field.
    /// - Returns: One score per priced runner, in input order; empty if no runner
    ///   is priced.
    /// - Note: Runners sharing an id (a malformed feed) all use the first
    ///   entry's price instead of crashing.
    static func score(runners: [Runner]) -> [MarketScore] {
        let priced = runners.filter { !$0.scratched && $0.market != nil }
        guard !priced.isEmpty else { return [] }

        // Force-unwrap is safe: `priced` keeps only runners with a market.
        // `uniquingKeysWith`: a malformed feed listing the same runner twice
        // must not crash the app — keep the first entry, as
        // `RaceDetailViewModel.makeTipRecord()` does.
        let rawImplied: [String: Double] = Dictionary(priced.map { ($0.id, $0.market!.rawImpliedWinProbability) }, uniquingKeysWith: { first, _ in first })
        let overround = rawImplied.values.reduce(0, +)
        guard overround > 0 else { return [] }

        let normalized = rawImplied.mapValues { $0 / overround }
        // Equal prices are common (two runners at $8); breaking ties by
        // saddlecloth number keeps the order identical on every load.
        let numberById = Dictionary(priced.map { ($0.id, $0.number) }, uniquingKeysWith: { first, _ in first })
        let rankById = rank(of: normalized, tieBreak: numberById)

        return priced.map { runner in
            MarketScore(
                runnerId: runner.id,
                marketRank: rankById[runner.id] ?? 0,
                marketProbability: normalized[runner.id] ?? 0
            )
        }
    }

    /// 1-based rank by descending probability.
    private static func rank(of probabilities: [String: Double], tieBreak: [String: Int]) -> [String: Int] {
        let ordered = probabilities.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return (tieBreak[lhs.key] ?? .max, lhs.key) < (tieBreak[rhs.key] ?? .max, rhs.key)
        }
        return Dictionary(uniqueKeysWithValues: ordered.enumerated().map { index, entry in (entry.key, index + 1) })
    }
}
