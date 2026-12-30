// FormScoreEngine.swift
// TipChecker · Scoring
//
// Ranks runners on past form (recent results, distance record and a
// career place-rate proxy for class), independent of the market.

import Foundation

/// One runner's form score and its parts. Components are on a 0–1 scale.
struct FormScore: Identifiable, Hashable {
    /// `Identifiable` conformance: the runner's id.
    var id: String { runnerId }
    /// The scored runner.
    let runnerId: String
    /// Weighted blend: 50% recent form, 25% distance, 25% class.
    let compositeScore: Double
    /// Recency-weighted finishing points over the last 5 runs.
    let recentFormComponent: Double
    /// Place rate at today's distance bucket (0.5 when there are no runs there).
    let distanceSuitabilityComponent: Double
    /// Career place rate, shrunk toward 0.3 for small samples.
    let classSuitabilityComponent: Double
    /// 1-based rank by composite score (1 = best form).
    let rank: Int
}

/// Ranks runners on past-performance data only (built from PuntersEdge
/// settled results by `PuntersEdgeClient.formRecords(for:)`) — entirely
/// independent of live market price, per the "two separate ranked
/// scores, not blended" requirement. Weights are named constants rather
/// than magic numbers so the heuristic stays legible and tunable.
enum FormScoreEngine {
    private static let recentFormWeight = 0.5
    private static let distanceSuitabilityWeight = 0.25
    private static let classSuitabilityWeight = 0.25

    /// Most recent runs count for more: run 1 back weighted highest,
    /// tapering off by run 5 back. Runs beyond 5 are ignored.
    private static let recencyWeights: [Double] = [1.0, 0.8, 0.6, 0.4, 0.25]

    /// Scores and ranks every runner that has form.
    ///
    /// - Parameters:
    ///   - runners: The field; scratched runners and runners with no `form` are left out.
    ///   - currentDistanceBucket: Today's race distance bucket; nil if the
    ///     distance is unknown (distance suitability is then neutral).
    /// - Returns: One score per runner with form, in input order (not rank order).
    static func score(runners: [Runner], currentDistanceBucket: DistanceBucket?) -> [FormScore] {
        let withForm = runners.filter { !$0.scratched && $0.form != nil }
        guard !withForm.isEmpty else { return [] }

        var raw: [(id: String, score: Double, recent: Double, distance: Double, classComp: Double)] = []
        for runner in withForm {
            // Force-unwrap is safe: `withForm` keeps only runners with form.
            let form = runner.form!
            let recent = recentFormComponent(form.pastRuns)
            let distance = distanceSuitabilityDetail(form.pastRuns, currentBucket: currentDistanceBucket).rate
            let classComp = classSuitabilityComponent(form.careerStats)
            let composite = recentFormWeight * recent
                + distanceSuitabilityWeight * distance
                + classSuitabilityWeight * classComp
            raw.append((runner.id, composite, recent, distance, classComp))
        }

        let ranked = raw.sorted { $0.score > $1.score }
        var rankById: [String: Int] = [:]
        for (index, entry) in ranked.enumerated() {
            rankById[entry.id] = index + 1
        }

        return raw.map {
            FormScore(
                runnerId: $0.id,
                compositeScore: $0.score,
                recentFormComponent: $0.recent,
                distanceSuitabilityComponent: $0.distance,
                classSuitabilityComponent: $0.classComp,
                rank: rankById[$0.id] ?? ranked.count
            )
        }
    }

    /// Recency-weighted points from finishing position: 1st=4, 2nd=3,
    /// 3rd=2, 4th=1, else 0 — normalized to a 0...1 scale.
    private static func recentFormComponent(_ runs: [PastRun]) -> Double {
        let recent = runs.sorted { $0.date > $1.date }.prefix(recencyWeights.count)
        guard !recent.isEmpty else { return 0 }

        var weightedSum = 0.0
        var weightTotal = 0.0
        for (index, run) in recent.enumerated() {
            let weight = recencyWeights[index]
            let points = pointsForPosition(run.position)
            weightedSum += weight * points
            weightTotal += weight
        }
        guard weightTotal > 0 else { return 0 }
        return (weightedSum / weightTotal) / 4.0
    }

    /// - Parameter position: Finishing position, if known.
    /// - Returns: 4 for a win down to 1 for fourth; 0 otherwise or when unknown.
    static func pointsForPosition(_ position: Int?) -> Double {
        switch position {
        case 1: return 4
        case 2: return 3
        case 3: return 2
        case 4: return 1
        default: return 0
        }
    }

    /// Up to the last 5 finishing positions, most recent first — the raw
    /// "form line" (e.g. 1-2-4-1-3) shown alongside the composite score
    /// so a comparison can point at specific runs, not just a number.
    ///
    /// - Parameter runs: Past runs in any order.
    /// - Returns: Up to 5 positions, newest first; nil where unknown.
    static func recentFormLine(_ runs: [PastRun]) -> [Int?] {
        runs.sorted { $0.date > $1.date }.prefix(recencyWeights.count).map(\.position)
    }

    /// Place record at one distance bucket.
    struct SuitabilityDetail {
        /// Top-three finishes at the distance.
        let placed: Int
        /// Runs at the distance.
        let total: Int
        /// `placed ÷ total`, or 0.5 (neutral) when `total` is 0.
        let rate: Double
    }

    /// Place strike rate restricted to past runs in the same distance
    /// bucket as today's race. Returns raw counts as well as the rate so
    /// an explanation can say "3 placings from 4 runs at this trip".
    ///
    /// - Parameters:
    ///   - runs: Past runs.
    ///   - currentBucket: Today's distance bucket.
    /// - Returns: Counts and rate at that distance.
    static func distanceSuitabilityDetail(_ runs: [PastRun], currentBucket: DistanceBucket?) -> SuitabilityDetail {
        guard let currentBucket else { return SuitabilityDetail(placed: 0, total: 0, rate: 0.5) } // unknown distance: neutral
        let sameDistance = runs.filter { DistanceBucket.classify(distanceMetres: $0.distanceMetres) == currentBucket }
        guard !sameDistance.isEmpty else { return SuitabilityDetail(placed: 0, total: 0, rate: 0.5) } // no data: neutral, not penalised
        let placed = sameDistance.filter { ($0.position ?? Int.max) <= 3 }.count
        return SuitabilityDetail(placed: placed, total: sameDistance.count, rate: Double(placed) / Double(sameDistance.count))
    }

    /// Career-wide place strike rate as a class-suitability proxy, with
    /// shrinkage toward 0.3 (a plausible field-average place rate) for
    /// small sample sizes so a single career start doesn't score 0 or 1.
    ///
    /// - Parameter stats: The runner's start and placing counts.
    /// - Returns: A 0–1 score; 0.3 for a horse with no starts.
    static func classSuitabilityComponent(_ stats: CareerStats) -> Double {
        let shrinkagePrior = 0.3
        let priorWeight = 5.0
        let observedWeight = Double(stats.starts)
        guard observedWeight + priorWeight > 0 else { return shrinkagePrior }
        return (stats.placeStrikeRate * observedWeight + shrinkagePrior * priorWeight) / (observedWeight + priorWeight)
    }
}
