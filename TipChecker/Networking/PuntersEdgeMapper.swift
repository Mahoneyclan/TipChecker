// PuntersEdgeMapper.swift
// TipChecker · Networking
//
// Turns PuntersEdge responses into the app's Race and Runner types.

import Foundation

/// Maps PuntersEdge's wire format into the canonical `Race` domain
/// model. Live races get only their scratched runners (`/events` has no
/// full field — see `PuntersEdgeClient`'s type doc); settled races get every runner
/// with its finishing position.
enum PuntersEdgeMapper {
    private static let meetingDateFormatter = AUCalendar.dayFormatter("yyyy-MM-dd")

    /// The single definition of "one meeting", used both to group races
    /// into `Meeting`s and to stamp `Race.meetingId` so the two always agree.
    ///
    /// - Parameters:
    ///   - venueId: PuntersEdge's stable venue slug.
    ///   - startTime: Any race start time at that meeting; only its Sydney
    ///     date is used.
    /// - Returns: `"<venueId>-<yyyy-MM-dd>"`.
    ///   - country: The feed's country code. Overseas meetings get it as a
    ///     prefix, because course names repeat across countries (Ascot races
    ///     in Perth and in England); Australian keys are unchanged.
    static func meetingKey(venueId: String, startTime: Date, country: String? = nil) -> String {
        "\(countryPrefix(country))\(venueId)-\(meetingDateFormatter.string(from: startTime))"
    }

    /// "" for Australia (or not yet known), else e.g. "gb-": keeps
    /// Australian meeting keys and made-up race ids exactly as before.
    static func countryPrefix(_ country: String?) -> String {
        guard let country, RacingCountry.from(code: country) != .australia else { return "" }
        return "\(country.lowercased())-"
    }

    /// The venue slug for meeting keys and fallback race ids: the feed's own
    /// `venue_id`, else one built from the name the same way the acceptance
    /// card does ("Sandown Hillside" → "sandown-hillside", which is also the
    /// feed's slug). Why: the spec allows a null `venue_id`, and requiring it
    /// silently dropped those races from the Races list.
    ///
    /// - Parameters:
    ///   - venueId: The feed's slug, if sent.
    ///   - venue: The venue's display name.
    /// - Returns: A non-empty slug whenever the name has letters or digits.
    static func venueSlug(_ venueId: String?, venue: String) -> String {
        if let venueId, !venueId.isEmpty { return venueId }
        return VenueName.words(venue).joined(separator: "-")
    }

    /// Builds a live `Race` from `/events`: metadata plus scratched runners
    /// only (the full field is filled in later by `RaceDetailViewModel`).
    ///
    /// - Parameter event: One decoded event.
    /// - Returns: The race; a missing name becomes "R{n}", a missing distance 0.
    static func race(from event: PEEvent) -> Race {
        let conditionsText = (event.conditions ?? event.raceClass ?? "")
        let raceType = inferRaceType(from: conditionsText)
        let grade = inferGrade(from: conditionsText, raceClass: event.raceClass)
        let raceName = event.raceName ?? "R\(event.raceNumber)"

        let scratchedRunners = event.scratchings.map { scratching in
            Runner(
                id: "\(event.raceId)-\(scratching.number)",
                raceId: event.raceId,
                number: scratching.number,
                name: scratching.name,
                barrier: scratching.barrier,
                jockey: nil,
                trainer: nil,
                scratched: true,
                market: nil,
                form: nil
            )
        }

        return Race(
            id: event.raceId,
            meetingId: meetingKey(venueId: venueSlug(event.venueId, venue: event.venue), startTime: event.startTime, country: event.country),
            track: event.venue,
            raceNumber: event.raceNumber,
            name: raceName,
            raceType: raceType,
            grade: grade,
            distanceMetres: event.distanceM ?? 0,
            startTime: event.startTime,
            runners: scratchedRunners,
            country: event.country
        )
    }

    /// Builds a settled `Race` from `/v1/racing/results` — every runner
    /// already carries `finishingPosition`, which is what
    /// `Race.isSettled` and `RaceDetailViewModel` key off to skip live
    /// provider calls entirely for a race that's already been run.
    /// Grade/type inference here only has the race *name* to go on (no
    /// `race_class`/`conditions` field exists on this endpoint), so it's
    /// weaker than the live path — a Group 1 whose name doesn't literally
    /// say "Group 1" will fall back to `.ungraded`.
    static func settledRace(from result: PEResultRace) -> Race {
        // Fall back to a bare "R{n}" label when the name itself is
        // missing — see `PEResultRace`'s doc comment. Grade/type
        // inference just gets weaker for that one race (no name to
        // pattern-match against), not broken.
        let raceName = result.raceName ?? "R\(result.raceNumber)"
        let raceType = inferRaceType(from: raceName)
        let grade = inferGrade(from: raceName, raceClass: nil)
        // `race_id` is occasionally null even on an otherwise complete
        // race (a genuine PuntersEdge data-quality gap, unrelated to
        // fill status) — venue + race number + date is stable and
        // unique enough as a fallback identifier.
        let venueId = venueSlug(result.venueId, venue: result.venue)
        let raceId = result.raceId ?? "\(countryPrefix(result.country))\(venueId)-r\(result.raceNumber)-\(meetingDateFormatter.string(from: result.startTime))"
        let runners = resultRunners(from: result, raceId: raceId)

        return Race(
            id: raceId,
            meetingId: meetingKey(venueId: venueId, startTime: result.startTime, country: result.country),
            track: result.venue,
            raceNumber: result.raceNumber,
            name: raceName,
            raceType: raceType,
            grade: grade,
            distanceMetres: result.distanceM ?? 0,
            startTime: result.startTime,
            runners: runners,
            country: result.country
        )
    }

    /// Wraps a recorded starting price as a `MarketPrice` so a settled
    /// race can flow through the exact same `MarketScoreEngine` a live
    /// race uses — this is real recorded market data (what the market
    /// actually priced this runner at post time), not a live feed, but
    /// the overround-removal and ranking math is identical either way.
    private static func startingPriceMarket(_ sp: Double?, at raceTime: Date) -> MarketPrice? {
        guard let sp, sp > 0 else { return nil }
        return MarketPrice(source: .puntersEdge, winOdds: sp, placeOdds: nil, lastUpdated: raceTime)
    }

    /// `runners` (jockey/trainer/box, full field) when PuntersEdge's
    /// field-fill pass has completed; otherwise falls back to `placings`
    /// (name/number/position only, finishers only) plus `deductions`
    /// (the scratched runners `placings` alone wouldn't mention) — both
    /// of which are confirmed always present regardless of fill status.
    private static func resultRunners(from result: PEResultRace, raceId: String) -> [Runner] {
        if let runners = result.runners, !runners.isEmpty {
            return runners.map { runner in
                Runner(
                    id: "\(raceId)-\(runner.number)",
                    raceId: raceId,
                    number: runner.number,
                    name: runner.name,
                    barrier: runner.box,
                    jockey: runner.jockey,
                    trainer: runner.trainer,
                    // Only an explicit scratching counts: a runner whose
                    // status is missing still ran (it has a position/SP).
                    scratched: runner.status?.lowercased().contains("scratch") == true,
                    market: startingPriceMarket(runner.sp, at: result.startTime),
                    form: nil,
                    finishingPosition: runner.position
                )
            }
        }

        let finishers = result.placings.map { placing in
            Runner(
                id: "\(raceId)-\(placing.number)",
                raceId: raceId,
                number: placing.number,
                name: placing.name,
                barrier: nil,
                jockey: nil,
                trainer: nil,
                scratched: false,
                market: startingPriceMarket(placing.sp, at: result.startTime),
                form: nil,
                finishingPosition: placing.position
            )
        }
        let scratched = (result.deductions ?? []).map { deduction in
            Runner(
                id: "\(raceId)-\(deduction.number)",
                raceId: raceId,
                number: deduction.number,
                name: deduction.name,
                barrier: nil,
                jockey: nil,
                trainer: nil,
                scratched: true,
                market: nil,
                form: nil,
                finishingPosition: nil
            )
        }
        return finishers + scratched
    }

    /// Reads the weight conditions out of a conditions line or race name.
    ///
    /// - Parameter conditions: Free text such as "BenchMark 66, Handicap".
    /// - Returns: The race type, or `.unclassified` when none is named.
    static func inferRaceType(from conditions: String) -> RaceType {
        let lower = conditions.lowercased()
        if lower.contains("weight for age") { return .weightForAge }
        if lower.contains("set weights and penalties") || lower.contains("set weights & penalties") { return .setWeightsPenalties }
        if lower.contains("set weights") { return .setWeights }
        if lower.contains("quality") { return .quality }
        if lower.contains("handicap") { return .handicap }
        return .unclassified
    }

    /// Reads a Group or Listed grade out of the conditions and class text.
    ///
    /// - Parameters:
    ///   - conditions: The conditions line or race name.
    ///   - raceClass: The class text, if the feed gives one.
    /// - Returns: The grade, or `.ungraded`.
    static func inferGrade(from conditions: String, raceClass: String?) -> RaceGrade {
        let haystack = "\(conditions) \(raceClass ?? "")".lowercased()
        if haystack.contains("group 1") || haystack.contains("group1") { return .group1 }
        if haystack.contains("group 2") || haystack.contains("group2") { return .group2 }
        if haystack.contains("group 3") || haystack.contains("group3") { return .group3 }
        if haystack.contains("listed") { return .listed }
        return .ungraded
    }
}
