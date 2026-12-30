// TipRecord+Result.swift
// TipChecker · Models/Persistence
//
// Recording a logged tip's result, automatically or typed in, and how the
// market and form favourites fared in the same race.

import Foundation

extension TipRecord {
    /// Fills in the result from a settled race: the top-3 runner numbers,
    /// the tip's own position, the favourites' positions and the field size
    /// at the jump, plus the market snapshot from the starting prices when
    /// none was captured before the jump (`applyStartingPrices(from:)`). Shared by auto-settlement and by opening a race that
    /// has already run, so the two paths can't record a result differently.
    ///
    /// Does nothing if the race carries no finishing positions yet, or if
    /// the user typed this record's result (`ResultSource` precedence).
    ///
    /// - Parameters:
    ///   - race: A settled race (runners carry `finishingPosition`).
    ///   - source: Where `race` came from.
    /// - Note: Mutates this model; call on the main actor and save the context.
    func applyResult(from race: Race, source: ResultSource = .puntersEdge) {
        guard ResultSource.automaticResultMayReplace(resultSource) else { return }
        let placings = race.runners
            .compactMap { runner -> (Int, Int)? in
                guard let position = runner.finishingPosition else { return nil }
                return (position, runner.number)
            }
            .sorted { $0.0 < $1.0 }
            .prefix(3)
            .map(\.1)
        guard !placings.isEmpty else { return }
        actualPlacings = placings
        resultSource = source

        // Name first: auto-settlement matched this race by the tip's name,
        // and a results feed's numbering is the less trusted of the two.
        let tip = race.runners.first { $0.name.caseInsensitiveCompare(friendTipRunnerName) == .orderedSame }
            ?? race.runners.first { $0.number == friendTipRunnerNumber }
        tipScratched = tip?.scratched ?? false
        finishingPosition = tipScratched ? nil : tip?.finishingPosition
        if let tip { applyStartingPrices(from: race, tipNumber: tip.number) }

        let marketFavourite = marketFavouriteRunnerNumber.flatMap { number in race.runners.first { $0.number == number } }
        marketFavouriteScratched = marketFavourite?.scratched ?? false
        marketFavouritePosition = marketFavouriteScratched ? nil : marketFavourite?.finishingPosition
        let formFavourite = formFavouriteRunnerNumber.flatMap { number in race.runners.first { $0.number == number } }
        formFavouriteScratched = formFavourite?.scratched ?? false
        formFavouritePosition = formFavouriteScratched ? nil : formFavourite?.finishingPosition

        // PuntersEdge only supplies the full field (jockey/barrier on
        // every runner) once its field-fill pass is done; before that the
        // runners are just `placings` + scratchings, which may leave out
        // non-finishers. Only trust the count from a full field — keep
        // whatever was captured at logging time otherwise.
        let hasFullField = race.runners.contains { $0.jockey != nil || $0.barrier != nil }
        if hasFullField {
            fieldSizeAtJump = race.fieldSize
        }
    }

    /// The safety net for a tip whose odds weren't captured before the jump:
    /// its market rank, the market favourite, its odds and its chance are
    /// taken from the race's starting prices, so the Scoreboard can still
    /// judge it against the market. Does nothing when a snapshot exists.
    ///
    /// Only when every starter has a starting price: chances worked out
    /// from part of the field (a half-published result) would be too high.
    ///
    /// - Parameters:
    ///   - race: The settled race; its runners carry starting prices as `market`.
    ///   - tipNumber: The tip's number in that race.
    private func applyStartingPrices(from race: Race, tipNumber: Int) {
        guard tipMarketProbabilityAtTip == nil, marketFavouriteRunnerNumber == nil else { return }
        let starters = race.runners.filter { !$0.scratched }
        guard !starters.isEmpty, starters.allSatisfy({ $0.market != nil }) else { return }
        let scores = MarketScoreEngine.score(runners: race.runners)
        guard let tip = race.runners.first(where: { $0.number == tipNumber }),
              let tipScore = scores.first(where: { $0.runnerId == tip.id }) else { return }
        marketRankAtTip = tipScore.marketRank
        marketFavouriteRunnerNumber = scores.min { $0.marketRank < $1.marketRank }
            .flatMap { score in race.runners.first { $0.id == score.runnerId }?.number }
        tipOddsAtTip = tip.market?.winOdds
        tipMarketProbabilityAtTip = tipScore.marketProbability
        tipOddsSourceRaw = MarketPrice.Source.puntersEdge.rawValue
        marketFromStartingPrice = true
    }

    /// Records a result typed in Settle Result. It takes precedence over
    /// every automatic result from then on (see `ResultSource`).
    ///
    /// Only the top three are typed, so a favourite's position is its slot
    /// there, or unknown if it isn't listed; whether it was scratched isn't
    /// asked, so it is assumed to have run.
    ///
    /// - Parameters:
    ///   - placings: Runner numbers of the placegetters, first to third.
    ///   - position: The tip's finishing position, if typed.
    ///   - scratched: Whether the tip was scratched.
    ///   - fieldSize: Runners at the jump, if typed.
    /// - Note: Mutates this model; call on the main actor and save the context.
    func applyManualResult(placings: [Int], position: Int?, scratched: Bool, fieldSize: Int?) {
        actualPlacings = placings
        tipScratched = scratched
        finishingPosition = scratched ? nil : position
        fieldSizeAtJump = fieldSize
        marketFavouritePosition = marketFavouriteRunnerNumber.flatMap { placings.firstIndex(of: $0) }.map { $0 + 1 }
        formFavouritePosition = formFavouriteRunnerNumber.flatMap { placings.firstIndex(of: $0) }.map { $0 + 1 }
        marketFavouriteScratched = false
        formFavouriteScratched = false
        resultSource = .manual
    }

    /// Whether the market favourite at logging time won; nil if unsettled,
    /// unknown, or the favourite was scratched (void, not a loss).
    /// Baseline for the Scoreboard.
    var marketFavouriteWon: Bool? {
        Self.favouriteWon(marketFavouriteRunnerNumber, position: marketFavouritePosition,
                          scratched: marketFavouriteScratched, placings: actualPlacings)
    }

    /// Whether the form favourite at logging time won; see `marketFavouriteWon`.
    var formFavouriteWon: Bool? {
        Self.favouriteWon(formFavouriteRunnerNumber, position: formFavouritePosition,
                          scratched: formFavouriteScratched, placings: actualPlacings)
    }

    /// The position is preferred because it handles a dead heat for first;
    /// records settled before V4 have only the placings.
    private static func favouriteWon(_ number: Int?, position: Int?, scratched: Bool, placings: [Int]) -> Bool? {
        guard !placings.isEmpty, let number, !scratched else { return nil }
        if let position { return position == 1 }
        return placings.first == number
    }
}
