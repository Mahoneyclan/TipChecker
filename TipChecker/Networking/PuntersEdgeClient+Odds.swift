// PuntersEdgeClient+Odds.swift
// TipChecker · Networking
//
// Odds: the best bookmaker price for every runner in every race of the
// next 24 hours, from one `/best-odds` call.

import Foundation

extension PuntersEdgeClient {
    /// How long one odds pull is reused. Why 5 minutes: prices move, but each
    /// pull costs 3 credits, and one pull covers every race in the next 24
    /// hours, so opening several races (or topping up tipped ones) shares it.
    static let oddsFreshness: TimeInterval = 5 * 60

    /// Best win (and place) price per runner, matched by race id, else by
    /// race number, day and venue (`VenueName`: a race from the acceptance
    /// card has no id and an official venue name).
    ///
    /// Bookmakers open markets from about the evening before, and the free
    /// plan sees 24 hours ahead, so an empty answer for a race further out
    /// is expected, not an error.
    ///
    /// - Parameter race: The race to price.
    /// - Returns: Prices keyed by runner number; empty when no bookmaker
    ///   prices the race yet.
    /// - Throws: `NetworkError` on missing key, HTTP or decoding failures.
    func marketPrices(for race: Race) async throws -> [Int: MarketPrice] {
        guard let match = try await pricedRace(for: race) else { return [:] }

        var prices: [Int: MarketPrice] = [:]
        for runner in match.runners {
            guard let winPrice = runner.bestWin?.price, winPrice > 0 else { continue }
            prices[runner.number] = MarketPrice(
                source: .puntersEdge,
                winOdds: winPrice,
                placeOdds: runner.bestPlace?.price,
                lastUpdated: now()
            )
        }
        return prices
    }

    /// The race's field from the odds list, for an overseas race (not on
    /// Racing Australia's card). Costs nothing extra when the odds pull is
    /// fresh; 3 credits otherwise.
    ///
    /// - Parameter race: The race to look up.
    /// - Returns: Its runners (keyed to `race.id`); empty when no bookmaker
    ///   lists the race yet.
    /// - Throws: `NetworkError` on missing key, HTTP or decoding failures.
    func oddsFieldRunners(for race: Race) async throws -> [Runner] {
        guard let match = try await pricedRace(for: race) else { return [] }
        return match.runners.map { runner in
            Runner(
                id: "\(race.id)-\(runner.number)",
                raceId: race.id,
                number: runner.number,
                name: runner.name,
                barrier: runner.barrier,
                jockey: runner.jockey,
                trainer: runner.trainer,
                scratched: false,
                market: nil,
                form: nil
            )
        }
    }

    /// The odds-list entry for a race: by race id, else by race number, day,
    /// country and venue (`VenueName`: a race from the acceptance card has no id and
    /// an official venue name).
    private func pricedRace(for race: Race) async throws -> PEBestOddsRace? {
        let priced = try await bestOddsNext24Hours()
        let sameNumberAndDay = priced.filter { candidate in
            candidate.raceNumber == race.raceNumber
                && candidate.startTime.map { AUCalendar.isSameDay($0, race.startTime) } == true
                // Course names repeat across countries (Ascot: Perth and England).
                && RacingCountry.from(code: candidate.country) == race.racingCountry
        }
        return priced.first(where: { $0.raceId == race.id })
            ?? VenueName.best(for: race.track, in: sameNumberAndDay, name: { $0.venue ?? "" })
    }

    /// Every priced race in the next 24 hours, from `oddsCache` while it's
    /// fresh (3 credits otherwise). `include_unresolved` for the same reason
    /// as `/events`: most of an Australian card has no country at first.
    private func bestOddsNext24Hours() async throws -> [PEBestOddsRace] {
        if let cached = oddsCache, now().timeIntervalSince(cached.fetchedAt) < Self.oddsFreshness {
            return cached.races
        }
        let races = try await get(
            path: "/v1/racing/best-odds",
            query: ["categories": "horse", "country": countryQuery, "include_unresolved": "true", "hours_ahead": "24", "num_races": "150"],
            as: LossyArray<PEBestOddsRace>.self
        ).elements
        oddsCache = (now(), races)
        return races
    }
}
