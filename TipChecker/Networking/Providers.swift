// Providers.swift
// TipChecker · Networking
//
// The provider protocols the app depends on (calendar, odds, form, field,
// cache clearing), so views and tests can swap real clients for mocks.

import Foundation

/// AU race calendar + settled results. Runner number (saddlecloth) is the
/// key every other provider's data is joined on.
protocol RaceCalendarProviding: Sendable {
    /// Meetings for one AU calendar day (Sydney time).
    ///
    /// Today and tomorrow come from the live feed (today also merges in
    /// races already run); past days return settled races with results;
    /// days more than one ahead return nothing. See
    /// `PuntersEdgeClient.meetings(on:)` for the feed's limits.
    ///
    /// - Parameter date: Any instant on the wanted day.
    /// - Returns: The day's meetings; may be empty.
    /// - Throws: `NetworkError` on missing credentials, HTTP or decoding failures.
    func meetings(on date: Date) async throws -> [Meeting]
}

/// Live/delayed exchange-implied odds for a race's runners, keyed by
/// runner number (saddlecloth) rather than a provider-specific id, since
/// that's the only identifier every provider agrees on.
protocol MarketOddsProviding: Sendable {
    /// Current prices for a race.
    ///
    /// - Parameter race: The race to price.
    /// - Returns: Prices keyed by runner number; empty when the provider has
    ///   no market for the race (not an error).
    /// - Throws: `NetworkError` on request failures.
    func marketPrices(for race: Race) async throws -> [Int: MarketPrice]
}

/// Past-performance form data for a race's runners, keyed by runner number.
protocol FormDataProviding: Sendable {
    /// Form for every runner that could be found.
    ///
    /// - Parameter race: The race whose runners to look up (uses `runners`
    ///   and `startTime`).
    /// - Returns: Form keyed by runner number; runners with no history are absent.
    /// - Throws: `NetworkError` on request failures.
    func formRecords(for race: Race) async throws -> [Int: FormRecord]
}

/// Full runner identity (number, name, barrier, jockey, trainer) for a
/// race. Needed because today's race calendar lists scratchings only; the
/// field comes from the day's acceptance card.
protocol RaceFieldProviding: Sendable {
    /// The race's full field.
    ///
    /// - Parameter race: The race to look up.
    /// - Returns: All runners, or an empty array when the field isn't
    ///   published yet (not an error).
    /// - Throws: `NetworkError` on request failures.
    func fieldRunners(for race: Race) async throws -> [Runner]
}

/// Backs Settings' "Clear results cache" button — only `PuntersEdgeClient`
/// conforms, since it's the only provider with a permanent on-disk cache
/// that can otherwise get stuck on a partially-published or degraded day.
protocol ResultsCacheClearing: Sendable {
    /// Deletes every cached results day, in memory and on disk. The next
    /// fetch of any past day spends PuntersEdge credits again.
    ///
    /// - Throws: A file error if a cached day couldn't be deleted.
    func clearResultsCache() async throws
}
