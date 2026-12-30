// RaceDetailViewModel+Summary.swift
// TipChecker · Views/Field
//
// Race Detail's read-only conclusions: the settled-race summary, the
// one-line verdict and the form comparison.

import Foundation

extension RaceDetailViewModel {
    /// One runner's identity and finishing position, for the result summary.
    struct RunnerOutcome {
        /// Saddlecloth number.
        let number: Int
        /// Horse name.
        let name: String
        /// Where it finished; nil if unknown.
        let finishingPosition: Int?
    }

    /// What each predictor picked in a settled race, and how those runners finished.
    struct PredictionVsResultSummary {
        /// The friend's tip, if one is selected.
        let friendTip: RunnerOutcome?
        /// The market's top-ranked runner.
        let marketFavourite: RunnerOutcome?
        /// The form score's top-ranked runner.
        let formFavourite: RunnerOutcome?
        /// The actual winner.
        let winner: RunnerOutcome?
    }

    /// The direct "did the predictor identify a better alternative"
    /// answer for a settled race: what the market/form ranked #1, what
    /// the friend actually tipped, and how each fared against the real
    /// result — all computed from the same `marketScores`/`formScores`
    /// live races use, since a settled race's runners carry a genuine
    /// recorded market price (starting price) rather than a live one.
    var predictionVsResultSummary: PredictionVsResultSummary? {
        guard race.isSettled else { return nil }

        func outcome(forRunnerId id: String) -> RunnerOutcome? {
            guard let match = race.runners.first(where: { $0.id == id }) else { return nil }
            return RunnerOutcome(number: match.number, name: match.name, finishingPosition: match.finishingPosition)
        }

        let friendTip = friendTipRunnerNumber
            .flatMap { runner(number: $0) }
            .map { RunnerOutcome(number: $0.number, name: $0.name, finishingPosition: $0.finishingPosition) }
        let marketFavourite = marketScores.min { $0.marketRank < $1.marketRank }.flatMap { outcome(forRunnerId: $0.runnerId) }
        let formFavourite = formScores.min { $0.rank < $1.rank }.flatMap { outcome(forRunnerId: $0.runnerId) }
        let winner = race.runners.first { $0.finishingPosition == 1 }
            .map { RunnerOutcome(number: $0.number, name: $0.name, finishingPosition: 1) }

        guard friendTip != nil || marketFavourite != nil || formFavourite != nil else { return nil }
        return PredictionVsResultSummary(friendTip: friendTip, marketFavourite: marketFavourite, formFavourite: formFavourite, winner: winner)
    }

    /// The tip card's sentence once a tip is flagged, in plain words: where
    /// the market and form place it, which rates it higher, and its chance
    /// from the price. `formComparisonAgainstTopPick()` below explains *why*
    /// in detail.
    ///
    /// Nil until a tip is selected and at least one of its ranks is known.
    var verdictLine: String? {
        guard let friendTip = friendTipRunnerNumber, runner(number: friendTip) != nil else { return nil }
        let market = marketScore(forRunnerNumber: friendTip)
        let marketRank = market?.marketRank
        let formRank = formScore(forRunnerNumber: friendTip)?.rank
        guard marketRank != nil || formRank != nil else { return nil }

        var sentences: [String] = []
        if let marketRank {
            sentences.append(marketRank == 1
                ? "The market's favourite (1st of \(race.fieldSize))."
                : "\(Ordinal.string(marketRank)) in the market of \(race.fieldSize).")
        }
        // Form ranks only runners that have form, so say so rather than
        // implying a rank within the whole field.
        if let formRank { sentences.append("Form ranks it \(Ordinal.string(formRank)) of \(formScores.count) with form.") }
        if let marketRank, let formRank {
            if formRank < marketRank {
                sentences.append("Form rates it higher than the market does.")
            } else if formRank > marketRank {
                sentences.append("The market rates it higher than form does.")
            } else {
                sentences.append("Form and market agree.")
            }
        }
        if let probability = market?.marketProbability {
            sentences.append("The market gives it about a \(Int((probability * 100).rounded()))% chance.")
        }
        return sentences.joined(separator: " ")
    }

    /// Explains why the friend's tip ranks where it does on form versus
    /// the best-ranked other runner — the #1 form pick, or #2 when the tip
    /// is itself #1. This is the "which one has better form and why"
    /// comparison shown on Race Detail.
    ///
    /// - Returns: The explanation, or nil if the tip or the comparison
    ///   runner has no form.
    func formComparisonAgainstTopPick() -> FormComparisonExplanation? {
        guard let friendTip = friendTipRunnerNumber, let tip = runner(number: friendTip) else { return nil }
        return FormComparisonExplainer.explainAgainstTopPick(
            tip: tip, runners: race.runners, scores: formScores, distanceBucket: race.knownDistanceBucket)
    }
}
