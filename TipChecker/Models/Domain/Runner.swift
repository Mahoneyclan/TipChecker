// Runner.swift
// TipChecker · Models/Domain
//
// One horse in a race, plus the market price and form data that the
// providers attach to it.

import Foundation

/// One horse in a race.
///
/// Identity fields come from whichever provider seeded the field; `market`
/// and `form` are filled in afterwards by `RaceDetailViewModel`.
struct Runner: Identifiable, Codable, Hashable {
    /// "{raceId}-{number}" — unique within the app because race ids are.
    let id: String
    /// Id of the race this runner belongs to.
    let raceId: String
    /// Saddlecloth number — the key used everywhere to join providers' data.
    let number: Int
    /// Horse name as the seeding provider spells it.
    let name: String
    /// Barrier (starting gate); nil when the provider didn't supply it.
    let barrier: Int?
    /// Jockey name, if known.
    let jockey: String?
    /// Trainer name, if known.
    let trainer: String?
    /// True when the runner has been withdrawn and won't start.
    var scratched: Bool
    /// Latest win/place price; nil until a market provider has priced it.
    var market: MarketPrice?
    /// Recent form; nil until `FormDataProviding` has loaded it.
    var form: FormRecord?
    /// Final finishing position, populated only when this runner came
    /// from a settled/past race (PuntersEdge's `/results`, not
    /// `/events`) — nil for every live/upcoming race. `Race.isSettled`
    /// reads this to decide whether to skip live provider calls.
    var finishingPosition: Int? = nil
}

/// Pricing for one runner: PuntersEdge's best bookmaker price before the
/// race, or the recorded starting price for a settled race.
struct MarketPrice: Codable, Hashable {
    /// Which provider produced the price.
    ///
    /// - Important: Raw values are stored with logged tips
    ///   (`TipRecord.tipOddsSourceRaw`); never rename them.
    enum Source: String, Codable {
        /// Betfair Exchange. Read only from tips logged before 2026-11-02,
        /// when Betfair was dropped; nothing produces it now.
        case betfair
        /// PuntersEdge best-odds feed, or a recorded starting price for settled races.
        case puntersEdge
    }

    /// Provider that produced this price.
    let source: Source
    /// Decimal win odds (e.g. 3.5 means \$3.50 returned per \$1).
    let winOdds: Double
    /// Decimal place odds, when the provider offers them.
    let placeOdds: Double?
    /// When the price was fetched (or, for a starting price, the race's start time).
    let lastUpdated: Date

    /// Raw implied probability from decimal win odds (1 / odds), with no
    /// overround removal. Field-level overround normalisation happens in
    /// `MarketScoreEngine`, which has visibility into the whole field.
    var rawImpliedWinProbability: Double {
        guard winOdds > 0 else { return 0 }
        return 1.0 / winOdds
    }
}

/// A runner's recent form: summary counts plus the individual past runs.
struct FormRecord: Codable, Hashable {
    /// Starts and placings across the runs found (not a full career — see `PuntersEdgeClient.formRecords(for:)`).
    let careerStats: CareerStats
    /// Up to 10 most recent past runs, newest first.
    let pastRuns: [PastRun]
}

/// Start and placing counts for one runner.
struct CareerStats: Codable, Hashable {
    /// Number of starts counted.
    let starts: Int
    /// First-place finishes.
    let wins: Int
    /// Second-place finishes.
    let seconds: Int
    /// Third-place finishes.
    let thirds: Int

    /// Wins ÷ starts, 0–1; 0 when there are no starts (avoids dividing by zero).
    var winStrikeRate: Double {
        starts > 0 ? Double(wins) / Double(starts) : 0
    }

    /// Top-three finishes ÷ starts, 0–1; 0 when there are no starts.
    var placeStrikeRate: Double {
        starts > 0 ? Double(wins + seconds + thirds) / Double(starts) : 0
    }
}

/// One previous run by a horse, taken from settled results history.
struct PastRun: Codable, Hashable, Identifiable {
    /// Race name plus date — there's no provider id for a past run.
    var id: String { "\(raceName)-\(date.timeIntervalSince1970)" }

    /// Date of the past race.
    let date: Date
    /// Name of the past race.
    let raceName: String
    /// Class text; currently always nil (the results feed doesn't supply it).
    let raceClass: String?
    /// Distance of the past race in metres.
    let distanceMetres: Int
    /// Track rating; currently always nil (not in the results feed).
    let trackCondition: String?
    /// Finishing position; nil if unknown.
    let position: Int?
    /// Number of starters in that race.
    let starters: Int
    /// Beaten margin; currently always nil (not in the results feed).
    let margin: Double?
    /// Weight carried; currently always nil (not in the results feed).
    let weight: Double?
    /// Barrier drawn in that race, if known.
    let barrier: Int?
    /// Jockey in that race, if known.
    let jockey: String?
    /// Starting price (decimal odds), if recorded.
    let startingPrice: Double?
    /// Venue of the past race.
    let trackName: String
}
