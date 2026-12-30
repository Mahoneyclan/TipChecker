// BaseRateStore.swift
// TipChecker · Scoring
//
// Turns imported historical results into per-bucket win rates by market
// rank (how often the favourite, second favourite, … actually won).

import Foundation
import SwiftData

/// Historical favourite / 2nd-favourite / 3rd-favourite win rates for one
/// reference-class bucket, aggregated from imported `HistoricalRaceResult`
/// rows. `sampleSize` is surfaced so callers can discount buckets with too
/// few imported races to be trustworthy.
struct BucketBaseRate: Hashable {
    /// The bucket these rates describe.
    let bucketKey: RaceBucketKey
    /// Number of imported races in the bucket.
    let sampleSize: Int
    /// Win rate keyed by pre-race market rank, 1-based (key 1 = favourite).
    /// Ranks beyond what's tracked individually collapse into `otherWinRate`.
    let winRateByRank: [Int: Double]
    /// Win rate per runner for ranks 5 and beyond (wins ÷ untracked runner slots).
    let otherWinRate: Double

    /// Market ranks given their own win rate; everything else uses `otherWinRate`.
    static let trackedRanks = [1, 2, 3, 4]

    /// - Parameter rank: 1-based pre-race market rank.
    /// - Returns: Historical win rate (0–1) for that rank in this bucket.
    func winRate(forMarketRank rank: Int) -> Double {
        winRateByRank[rank] ?? otherWinRate
    }
}

/// Computes reference-class base rates from imported historical results.
/// This is a pure aggregation over whatever `HistoricalRaceResult` rows
/// exist on-device — it holds no state itself, so it's safe to recompute
/// on demand (e.g. after Settings' "Auto-Import Recent Results") rather
/// than caching.
enum BaseRateStore {
    /// Groups results by bucket and computes each bucket's win rates.
    ///
    /// - Parameter results: Imported historical races.
    /// - Returns: Base rates keyed by `RaceBucketKey.stableIdentifier`. Rows whose
    ///   identifier can't be parsed are skipped.
    static func computeBaseRates(from results: [HistoricalRaceResult]) -> [String: BucketBaseRate] {
        let grouped = Dictionary(grouping: results, by: \.bucketIdentifier)
        var output: [String: BucketBaseRate] = [:]

        for (identifier, races) in grouped {
            let total = races.count
            guard total > 0, let bucketKey = decodeBucketKey(from: identifier) else { continue }

            // Seed every tracked rank at 0 wins up front — otherwise a
            // rank that never won in this sample has no dictionary entry
            // and `winRate(forMarketRank:)` falls through to
            // `otherWinRate`, reporting a double-digit win rate for a
            // rank that actually won zero times.
            var winsByRank: [Int: Int] = Dictionary(uniqueKeysWithValues: BucketBaseRate.trackedRanks.map { ($0, 0) })
            var otherWins = 0
            // "Other" (rank 5+) is an aggregate over however many
            // untracked runners each race actually had, not one runner —
            // otherWinRate must be wins-per-untracked-runner-slot, not
            // wins-per-race, or it overstates every rank-5+ runner's
            // individual chance by the size of the untracked group.
            var otherRunnerSlots = 0
            for race in races {
                if BucketBaseRate.trackedRanks.contains(race.winningMarketRank) {
                    winsByRank[race.winningMarketRank, default: 0] += 1
                } else {
                    otherWins += 1
                }
                otherRunnerSlots += max(race.fieldSize - BucketBaseRate.trackedRanks.count, 0)
            }

            let winRateByRank = winsByRank.mapValues { Double($0) / Double(total) }
            let otherWinRate = otherRunnerSlots > 0 ? Double(otherWins) / Double(otherRunnerSlots) : 0
            output[identifier] = BucketBaseRate(
                bucketKey: bucketKey,
                sampleSize: total,
                winRateByRank: winRateByRank,
                otherWinRate: otherWinRate
            )
        }
        return output
    }

    /// Reconstructs a `RaceBucketKey` from its stable identifier so the
    /// UI can show a human-readable bucket name next to the sample size.
    private static func decodeBucketKey(from identifier: String) -> RaceBucketKey? {
        let parts = identifier.split(separator: "|").map(String.init)
        guard parts.count == 3,
              let weightingClass = RaceType.WeightingClass(rawValue: parts[0]),
              let fieldSizeBucket = FieldSizeBucket(rawValue: parts[1]),
              let distanceBucket = DistanceBucket(rawValue: parts[2]) else { return nil }
        return RaceBucketKey(weightingClass: weightingClass, fieldSizeBucket: fieldSizeBucket, distanceBucket: distanceBucket)
    }
}
