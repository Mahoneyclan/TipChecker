// Meeting.swift
// TipChecker · Models/Domain
//
// Provider-neutral race-meeting and race types that the networking
// layer maps into and every view, view model and scoring engine reads.

import Foundation

/// Canonical, provider-agnostic race meeting. Networking clients decode
/// their own wire formats and map into this type — nothing in Views or
/// Scoring ever sees a raw PuntersEdge payload.
struct Meeting: Identifiable, Codable, Hashable {
    /// Stable meeting key: venue id plus Sydney race date (see `PuntersEdgeMapper.meetingKey`).
    let id: String
    /// Venue name as the calendar provider spells it, e.g. "Randwick".
    let track: String
    /// Australian state code (e.g. "NSW"). Always nil from PuntersEdge, which doesn't supply it;
    /// only the mock provider fills it in.
    let state: String?
    /// Country code, e.g. "AU" or "GB" (see `RacingCountry`).
    let country: String
    /// The first race's start time, used as the meeting's date.
    let date: Date
    /// The meeting's races, sorted by race number when built by `PuntersEdgeClient`.
    var races: [Race]
}

/// One race within a meeting.
///
/// Live races arrive with only their scratched runners; the full field is
/// filled in later by `RaceDetailViewModel`. Settled (past) races arrive with
/// every runner already carrying `finishingPosition`.
struct Race: Identifiable, Codable, Hashable {
    /// Provider race id. For settled races with no PuntersEdge id, a fallback built
    /// from venue, race number and date.
    let id: String
    /// Key of the owning `Meeting` (same format as `Meeting.id`).
    let meetingId: String
    /// Venue name, duplicated from the meeting so a race can be shown on its own.
    let track: String
    /// Race number within the meeting (R1, R2, …).
    let raceNumber: Int
    /// Race name, or "R{number}" when the provider omits it.
    let name: String
    /// Weight conditions, inferred from the provider's conditions or name text.
    let raceType: RaceType
    /// Group/Listed grade, inferred from text; falls back to `.ungraded`.
    let grade: RaceGrade
    /// Race distance in metres; 0 when the provider omitted it (see
    /// `knownDistanceBucket`).
    let distanceMetres: Int
    /// Scheduled jump time.
    let startTime: Date
    /// Runners, including scratched ones (check `Runner.scratched`).
    var runners: [Runner]
    /// The feed's country code; nil when the feed hasn't confirmed it yet
    /// (treated as Australian, see `RacingCountry.from(code:)`). Optional
    /// with a default so results cached before countries existed still load.
    var country: String? = nil

    /// The race's country; nil for one the app doesn't offer.
    var racingCountry: RacingCountry? {
        RacingCountry.from(code: country)
    }

    /// True for Australian races, the only ones with form and race history.
    var isAustralian: Bool {
        racingCountry == .australia
    }

    /// The distance band, or nil when the distance is unknown. Why: the
    /// bucket key has to put a 0 m race somewhere (it lands in `.sprint`),
    /// so anything that scores by distance checks this first rather than
    /// treating an unknown distance as a sprint.
    var knownDistanceBucket: DistanceBucket? {
        distanceMetres > 0 ? DistanceBucket.classify(distanceMetres: distanceMetres) : nil
    }

    /// Number of runners still in the race (scratchings excluded).
    var fieldSize: Int {
        runners.filter { !$0.scratched }.count
    }

    /// True when this race came from a settled-results lookup (a past
    /// date) rather than the live calendar — those runners already carry
    /// `finishingPosition`, so there's no live market/form to fetch and
    /// nothing to gain from calling any of the live providers.
    var isSettled: Bool {
        runners.contains { $0.finishingPosition != nil }
    }

    /// The reference-class bucket (weighting class × field size × distance) used to
    /// look up the favourite's historical strike rate.
    var bucketKey: RaceBucketKey {
        RaceClassifier.bucket(raceType: raceType, fieldSize: fieldSize, distanceMetres: distanceMetres)
    }
}
