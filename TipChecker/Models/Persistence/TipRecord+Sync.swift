// TipRecord+Sync.swift
// TipChecker · Models/Persistence
//
// Rules for updating an already-logged tip when its race screen syncs
// again: what is frozen at logging time and what may still change.

import Foundation

extension TipRecord {
    /// Merges a freshly built record into this saved one.
    ///
    /// Why: the ranks and favourites are a snapshot of what was known when
    /// the tip was logged, and the Scoreboard judges the tip against them.
    /// Overwriting them on every reopen would judge it with hindsight (and
    /// a reopen with no odds available would wipe them). So:
    /// - **Tip changed:** a new tip gets a new snapshot (ranks, favourites,
    ///   odds); if the race is already settled, it also gets the new tip's
    ///   finishing position (and no scratching, which belonged to the old tip).
    /// - **Same tip:** snapshot fields are frozen; an empty one is filled in
    ///   only before the race starts (scores often arrive just after the
    ///   tip is tapped). The odds are filled as a set, so the price, its
    ///   chance and its source always belong together.
    /// - **Always:** the runner names. A result
    ///   if `latest` carries one, unless the user typed this record's
    ///   result (`ResultSource`). The field size follows late scratchings
    ///   until the race settles; after that only a result may change it.
    ///
    /// - Parameters:
    ///   - latest: A record built from the race screen's current state
    ///     (`RaceDetailViewModel.makeTipRecord()`); not inserted anywhere.
    ///   - raceHasStarted: Whether the race's start time has passed; ends
    ///     gap-filling for an unchanged tip.
    /// - Note: Mutates this model; call on the main actor and save the context.
    func merge(_ latest: TipRecord, raceHasStarted: Bool) {
        let tipChanged = friendTipRunnerNumber != latest.friendTipRunnerNumber
        if tipChanged {
            friendTipRunnerNumber = latest.friendTipRunnerNumber
            friendTipRunnerName = latest.friendTipRunnerName
            marketRankAtTip = latest.marketRankAtTip
            formRankAtTip = latest.formRankAtTip
            marketFavouriteRunnerNumber = latest.marketFavouriteRunnerNumber
            formFavouriteRunnerNumber = latest.formFavouriteRunnerNumber
            copyOdds(from: latest)
            // The favourites may be different runners now; their results
            // are re-derived below or by the next result.
            marketFavouritePosition = nil
            formFavouritePosition = nil
            marketFavouriteScratched = false
            formFavouriteScratched = false
        } else if !raceHasStarted {
            marketRankAtTip = marketRankAtTip ?? latest.marketRankAtTip
            formRankAtTip = formRankAtTip ?? latest.formRankAtTip
            marketFavouriteRunnerNumber = marketFavouriteRunnerNumber ?? latest.marketFavouriteRunnerNumber
            formFavouriteRunnerNumber = formFavouriteRunnerNumber ?? latest.formFavouriteRunnerNumber
            if tipOddsAtTip == nil { copyOdds(from: latest) }
        }

        if !latest.fieldRunnerNamesByNumber.isEmpty {
            fieldRunnerNamesByNumber = latest.fieldRunnerNamesByNumber
        }

        raceNumber = raceNumber ?? latest.raceNumber
        // The starting-price safety net (`applyStartingPrices`) fills an
        // empty market snapshot, whoever typed the result.
        if latest.marketFromStartingPrice, tipMarketProbabilityAtTip == nil, marketFavouriteRunnerNumber == nil {
            marketRankAtTip = latest.marketRankAtTip
            marketFavouriteRunnerNumber = latest.marketFavouriteRunnerNumber
            copyOdds(from: latest)
            marketFromStartingPrice = true
        }
        if latest.isSettled, ResultSource.automaticResultMayReplace(resultSource) {
            actualPlacings = latest.actualPlacings
            finishingPosition = latest.finishingPosition
            tipScratched = latest.tipScratched
            marketFavouritePosition = latest.marketFavouritePosition
            formFavouritePosition = latest.formFavouritePosition
            marketFavouriteScratched = latest.marketFavouriteScratched
            formFavouriteScratched = latest.formFavouriteScratched
            resultSource = latest.resultSource
        } else if tipChanged && isSettled {
            // The scratching belonged to the old tip.
            tipScratched = false
            // Settled by hand, so only the top three are known: the new
            // tip's position is its slot there, or unknown if it isn't
            // listed (keeping the old tip's position would be wrong).
            finishingPosition = actualPlacings.firstIndex(of: friendTipRunnerNumber).map { $0 + 1 }
            marketFavouritePosition = marketFavouriteRunnerNumber.flatMap { actualPlacings.firstIndex(of: $0) }.map { $0 + 1 }
            formFavouritePosition = formFavouriteRunnerNumber.flatMap { actualPlacings.firstIndex(of: $0) }.map { $0 + 1 }
        }

        // Nil (a settled race without a full field) never wipes a count,
        // and a typed result's field size is never replaced.
        if let fieldSize = latest.fieldSizeAtJump, !isSettled || (latest.isSettled && resultSource != .manual) {
            fieldSizeAtJump = fieldSize
        }
    }

    /// Copies the tip's odds, implied chance, their source and whether they
    /// are starting prices, as one set.
    private func copyOdds(from latest: TipRecord) {
        tipOddsAtTip = latest.tipOddsAtTip
        tipMarketProbabilityAtTip = latest.tipMarketProbabilityAtTip
        tipOddsSourceRaw = latest.tipOddsSourceRaw
        marketFromStartingPrice = latest.marketFromStartingPrice
    }

    /// Whether this record was logged for `race`.
    ///
    /// Why not just the race id: the same race has different ids in
    /// different feeds (the acceptance card, the live feed, results), or a
    /// made-up one. Matching on id alone made a logged race look un-tipped,
    /// and tapping a runner logged it twice. So, on the same Sydney day:
    /// - the tipped horse is in the field. Venue names aren't compared,
    ///   because the card spells them differently ("Royal Randwick"), and
    ///   none is needed: Racing Australia doesn't allow two racing horses
    ///   the same name, and a horse runs at most once a day;
    /// - or, for a race listed with scratchings only, the same race number
    ///   at the same venue (`VenueName`).
    ///
    /// - Parameter race: The race being shown.
    /// - Returns: True if the ids match, or a fallback matches.
    /// The race this record was logged for, from a day's races, trying the
    /// surest match first: the race id, then the tipped horse in the field,
    /// then race number and venue — but only when exactly one race fits.
    ///
    /// Why the order and the "exactly one": with several countries on, a
    /// course name can race twice in one Sydney day (Ascot in Perth and in
    /// England). An unclear match is left for the owner to settle by hand
    /// rather than settled against the wrong race.
    ///
    /// - Parameter races: Candidate races, e.g. one day's results.
    /// - Returns: The matching race, or nil when none or several fit.
    func bestMatch(in races: [Race]) -> Race? {
        if let byId = races.first(where: { $0.id == raceId }) { return byId }
        let sameDay = races.filter { AUCalendar.isSameDay(raceDate, $0.startTime) }
        if let byHorse = sameDay.first(where: { race in
            race.runners.contains { $0.name.caseInsensitiveCompare(friendTipRunnerName) == .orderedSame }
        }) {
            return byHorse
        }
        let byVenue = sameDay.filter { raceNumber == $0.raceNumber && VenueName.same(track, $0.track) }
        return byVenue.count == 1 ? byVenue.first : nil
    }

    func isLogged(for race: Race) -> Bool {
        if raceId == race.id { return true }
        guard AUCalendar.isSameDay(raceDate, race.startTime) else { return false }
        if race.runners.contains(where: { $0.name.caseInsensitiveCompare(friendTipRunnerName) == .orderedSame }) {
            return true
        }
        return raceNumber == race.raceNumber && VenueName.same(track, race.track)
    }
}
