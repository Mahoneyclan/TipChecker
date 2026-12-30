// FormComparisonExplainer.swift
// TipChecker · Scoring
//
// Builds the plain-English "why does this runner have better form"
// explanation shown when comparing the friend's tip with another runner.

import Foundation

/// Plain-English explanation of which of two runners has the better
/// form, and why — used by Race Detail (via `RaceDetailViewModel`) and
/// Tipster detail so "friend's tip ranks #4 on form" always comes with a
/// reason, not just a number.
struct FormComparisonExplanation {
    /// Id of the runner with the higher composite form score (the subject on a tie).
    let betterRunnerId: String
    /// True when the composite scores differ by less than 0.02.
    let isTie: Bool
    /// One-line verdict, e.g. "No. 4 Fast Lane has the stronger form".
    let headline: String
    /// Specific, numbers-backed reasons, most decisive first.
    let reasons: [String]
}

/// Pure functions that compare two runners' form and phrase the result.
enum FormComparisonExplainer {
    /// Everything the explainer needs about one runner.
    struct RunnerFormContext {
        /// The runner's id.
        let runnerId: String
        /// Label used in sentences, e.g. "No. 4 Fast Lane".
        let displayName: String
        /// The runner's form score from `FormScoreEngine`.
        let score: FormScore
        /// The runner's start and placing counts.
        let careerStats: CareerStats
        /// The runner's past runs.
        let pastRuns: [PastRun]
    }

    /// Compares two runners' form.
    ///
    /// A reason is added only when the gap on that component is meaningful
    /// (recent form > 0.05, distance place rate > 0.1, career place rate > 0.08),
    /// so the list doesn't pad itself with noise.
    ///
    /// - Parameters:
    ///   - subject: Usually the friend's tip.
    ///   - other: The runner to compare against.
    ///   - currentDistanceBucket: Today's race distance bucket; nil if unknown.
    /// - Returns: The verdict headline and its reasons, most decisive first.
    static func explain(
        subject: RunnerFormContext,
        against other: RunnerFormContext,
        currentDistanceBucket: DistanceBucket?
    ) -> FormComparisonExplanation {
        let delta = subject.score.compositeScore - other.score.compositeScore
        let tieThreshold = 0.02
        let isTie = abs(delta) < tieThreshold
        let betterId = isTie ? subject.runnerId : (delta > 0 ? subject.runnerId : other.runnerId)

        // Each reason below is attributed to whichever runner actually
        // leads on *that specific component* — not to whoever wins the
        // composite score. The composite is a weighted blend, so the
        // overall winner can easily trail on any one component; crediting
        // it with every component regardless would print reasons that
        // contradict the numbers right next to them.
        var reasons: [String] = []

        let subjectLine = formatFormLine(FormScoreEngine.recentFormLine(subject.pastRuns))
        let otherLine = formatFormLine(FormScoreEngine.recentFormLine(other.pastRuns))
        let recentDelta = subject.score.recentFormComponent - other.score.recentFormComponent
        if abs(recentDelta) > 0.05 {
            let (leaderName, leaderLine, laggardName, laggardLine) = recentDelta > 0
                ? (subject.displayName, subjectLine, other.displayName, otherLine)
                : (other.displayName, otherLine, subject.displayName, subjectLine)
            reasons.append("Recent form favours \(leaderName): \(leaderLine) vs \(laggardName)'s \(laggardLine).")
        }

        let subjectDistance = FormScoreEngine.distanceSuitabilityDetail(subject.pastRuns, currentBucket: currentDistanceBucket)
        let otherDistance = FormScoreEngine.distanceSuitabilityDetail(other.pastRuns, currentBucket: currentDistanceBucket)
        if currentDistanceBucket == nil {
            reasons.append("Today's distance isn't known, so distance suitability is a neutral factor here.")
        } else if subjectDistance.total == 0 && otherDistance.total == 0 {
            reasons.append("Neither runner has raced at today's distance before — distance suitability is a neutral factor here.")
        } else if subjectDistance.total == 0 {
            reasons.append("\(other.displayName) has placed \(otherDistance.placed)/\(otherDistance.total) at this trip; \(subject.displayName) hasn't raced at the distance.")
        } else if otherDistance.total == 0 {
            reasons.append("\(subject.displayName) has placed \(subjectDistance.placed)/\(subjectDistance.total) at this trip; \(other.displayName) hasn't raced at the distance.")
        } else if abs(subjectDistance.rate - otherDistance.rate) > 0.1 {
            let (leaderName, leaderDetail, laggardName, laggardDetail) = subjectDistance.rate > otherDistance.rate
                ? (subject.displayName, subjectDistance, other.displayName, otherDistance)
                : (other.displayName, otherDistance, subject.displayName, subjectDistance)
            reasons.append(
                "\(leaderName) has placed \(leaderDetail.placed)/\(leaderDetail.total) at this trip, "
                + "vs \(laggardName)'s \(laggardDetail.placed)/\(laggardDetail.total)."
            )
        }

        let careerDelta = subject.careerStats.placeStrikeRate - other.careerStats.placeStrikeRate
        if abs(careerDelta) > 0.08 {
            let (leader, laggard) = careerDelta > 0 ? (subject, other) : (other, subject)
            reasons.append(
                "\(leader.displayName) places at \(percent(leader.careerStats.placeStrikeRate)) over the last 30 days "
                + "(\(leader.careerStats.starts) starts) vs \(laggard.displayName)'s \(percent(laggard.careerStats.placeStrikeRate)) "
                + "(\(laggard.careerStats.starts) starts)."
            )
        }

        if reasons.isEmpty {
            reasons.append("The two are close on recent form, distance suitability and career strike rate — form doesn't clearly separate them.")
        }

        let headline: String
        if isTie {
            headline = "\(subject.displayName) and \(other.displayName) are close on form."
        } else {
            let winner = betterId == subject.runnerId ? subject : other
            let loserRank = betterId == subject.runnerId ? other.score.rank : subject.score.rank
            headline = "\(winner.displayName) has the stronger form (rank #\(winner.score.rank) vs #\(loserRank))."
        }

        return FormComparisonExplanation(
            betterRunnerId: betterId,
            isTie: isTie,
            headline: headline,
            reasons: reasons
        )
    }

    /// Compares a tipped runner with the best *other* runner on form — the
    /// top form pick, or the next-best when the tip already leads — so "which
    /// one has better form" is answered the same way on Race Detail and Tip
    /// Form.
    ///
    /// - Parameters:
    ///   - tip: The friend's tipped runner (must have `form`).
    ///   - runners: The field, with form attached where found.
    ///   - scores: Form scores for that field.
    ///   - distanceBucket: Today's race distance bucket; nil if unknown.
    /// - Returns: The explanation, or nil if the tip or the comparison runner
    ///   has no form or score.
    static func explainAgainstTopPick(
        tip: Runner,
        runners: [Runner],
        scores: [FormScore],
        distanceBucket: DistanceBucket?
    ) -> FormComparisonExplanation? {
        guard let tipForm = tip.form,
              let tipScore = scores.first(where: { $0.runnerId == tip.id }),
              let otherScore = scores.filter({ $0.runnerId != tip.id }).min(by: { $0.rank < $1.rank }),
              let other = runners.first(where: { $0.id == otherScore.runnerId }),
              let otherForm = other.form else { return nil }

        return explain(
            subject: context(for: tip, form: tipForm, score: tipScore),
            against: context(for: other, form: otherForm, score: otherScore),
            currentDistanceBucket: distanceBucket
        )
    }

    private static func context(for runner: Runner, form: FormRecord, score: FormScore) -> RunnerFormContext {
        RunnerFormContext(
            runnerId: runner.id,
            displayName: "No. \(runner.number) \(runner.name)",
            score: score,
            careerStats: form.careerStats,
            pastRuns: form.pastRuns
        )
    }

    private static func formatFormLine(_ positions: [Int?]) -> String {
        guard !positions.isEmpty else { return "no recent runs" }
        return positions.map { position -> String in
            guard let position else { return "-" }
            return position > 9 ? "9+" : "\(position)"
        }.joined(separator: "-")
    }

    private static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }
}
