// PuntersEdgeClient+Card.swift
// TipChecker · Networking
//
// The acceptance card: races for the next few days, and the full field for
// any race on a card (today's `/events` lists scratchings only). Overseas
// races take their field from the odds list.

import Foundation

extension PuntersEdgeClient {
    /// How long a fetched card is reused. Why 30 minutes: the card's
    /// scratchings change during the day, but a fresh card for every race
    /// opened would cost 2 credits each time.
    static let cardFreshness: TimeInterval = 30 * 60

    /// Every race on one day's acceptance card, with full fields.
    ///
    /// - Parameter day: Any instant on the wanted Sydney day.
    /// - Returns: The day's races; empty when Racing Australia hasn't
    ///   published the card yet.
    /// - Throws: `NetworkError` on missing key, HTTP or decoding failures.
    func cardRaces(onDay day: Date) async throws -> [Race] {
        PuntersEdgeMapper.cardRaces(from: try await card(onDay: day))
    }

    /// The race's full field from its day's acceptance card, matched by race
    /// id, else by race number and venue (`VenueName`: the card's official
    /// names differ from the live feed's).
    ///
    /// - Parameter race: The race to look up.
    /// - Returns: Its runners (re-keyed to `race.id`), or empty when the card
    ///   doesn't list the race.
    /// - Throws: `NetworkError` on missing key, HTTP or decoding failures.
    func fieldRunners(for race: Race) async throws -> [Runner] {
        // Overseas races aren't on Racing Australia's card; the bookmakers'
        // odds list names their runners instead.
        guard race.isAustralian else { return try await oddsFieldRunners(for: race) }
        let onCard = try await cardRaces(onDay: race.startTime)
        guard let match = onCard.first(where: { $0.id == race.id })
            ?? VenueName.best(for: race.track, in: onCard.filter { $0.raceNumber == race.raceNumber }, name: \.track)
        else { return [] }
        return match.runners.map { runner in
            Runner(
                id: "\(race.id)-\(runner.number)",
                raceId: race.id,
                number: runner.number,
                name: runner.name,
                barrier: runner.barrier,
                jockey: runner.jockey,
                trainer: runner.trainer,
                scratched: runner.scratched,
                market: nil,
                form: nil
            )
        }
    }

    /// One day's card, from `cardCache` while it's fresh (2 credits otherwise).
    private func card(onDay day: Date) async throws -> PEAcceptances {
        let key = Self.resultsDateFormatter.string(from: day)
        if let cached = cardCache[key], now().timeIntervalSince(cached.fetchedAt) < Self.cardFreshness {
            return cached.card
        }
        let card: PEAcceptances = try await get(path: "/v1/racing/acceptances", query: ["date": key])
        cardCache[key] = (now(), card)
        return card
    }
}
