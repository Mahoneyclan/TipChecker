// PuntersEdgeWire.swift
// TipChecker · Networking
//
// PuntersEdge JSON response shapes (field names after snake-case
// conversion), decoded leniently where the live feed is inconsistent.

import Foundation

/// PuntersEdge sends barrier numbers inconsistently — sometimes a JSON
/// number, sometimes a numeric string (confirmed live: `"barrier": "11"`
/// on an otherwise normal scratching entry, which broke decoding for
/// every race that day since one bad field fails the whole array).
/// This is the third distinct schema surprise from this API (after
/// nullable `runners` and nullable `race_id` on `/results`), so barrier
/// fields specifically get lenient decoding everywhere they appear
/// rather than patching just the one call site that happened to crash.
extension KeyedDecodingContainer {
    /// - Parameter key: The field to read.
    /// - Returns: The value as an `Int` whether sent as a number or a numeric string; nil if absent or unparseable.
    func decodeLenientIntIfPresent(forKey key: Key) throws -> Int? {
        if let intValue = try? decodeIfPresent(Int.self, forKey: key) {
            return intValue
        }
        if let stringValue = try? decodeIfPresent(String.self, forKey: key) {
            return Int(stringValue)
        }
        return nil
    }
}

/// A runner scratched from an upcoming race (`/events`).
struct PEScratching: Decodable {
    /// Horse name.
    let name: String
    /// Saddlecloth number.
    let number: Int
    /// Barrier; decoded leniently (it may arrive as a string).
    let barrier: Int?

    /// JSON keys (after snake-case conversion).
    enum CodingKeys: String, CodingKey { case name, number, barrier }

    /// Decodes leniently where the feed is inconsistent (see `decodeLenientIntIfPresent`).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        number = try container.decode(Int.self, forKey: .number)
        barrier = try container.decodeLenientIntIfPresent(forKey: .barrier)
    }
}

/// One upcoming race from `/v1/racing/events`.
struct PEEvent: Decodable {
    /// PuntersEdge race id.
    let raceId: String
    /// Venue display name.
    let venue: String
    /// Stable venue slug, used in meeting keys. Null on some races (the
    /// provider's spec allows it); `PuntersEdgeMapper.venueSlug` then builds
    /// one from the name, so the race isn't dropped.
    let venueId: String?
    /// Race number at the meeting.
    let raceNumber: Int
    // Confirmed live (same data-quality class as `PEResultRace.raceName`
    // below): occasionally null even though it looks mandatory. A batch
    // decode of `[PEEvent]` would otherwise fail atomically for the
    // whole day over one race's missing name.
    /// Race name; occasionally null.
    let raceName: String?
    /// Class text, e.g. "BenchMark 50".
    let raceClass: String?
    /// Conditions text, used to infer race type and grade.
    let conditions: String?
    // Same data-quality gap as raceName — occasionally null. Falls back
    // to 0 in `PuntersEdgeMapper`, which reads as an obvious placeholder
    // ("0m") in the UI rather than a silently-wrong guessed distance,
    // and only ever affects the one race that's missing it.
    /// Distance in metres; occasionally null.
    let distanceM: Int?
    /// Scheduled start time.
    let startTime: Date
    /// Country code; null while the meeting isn't confirmed, which the
    /// client asks for with `include_unresolved=true`.
    let country: String?
    /// Runners scratched so far.
    let scratchings: [PEScratching]
}

/// One settled race from `/v1/racing/results` — a materially different
/// shape from `PEEvent`: no `race_class`/`conditions` field at all (so
/// grade/type here can only be inferred from the race name, weaker than
/// the live path), and two fields that look mandatory but are confirmed
/// live to sometimes not be:
/// - `runners` — despite carrying jockey/trainer/box and looking like
///   the authoritative field — comes back **`null`** whenever
///   PuntersEdge's Racing-Australia field-fill pass hasn't completed for
///   that race yet (`field_status: "pending"` explains this in the
///   payload itself). `placings` is always populated regardless, so
///   it's the fallback when `runners` is absent.
/// - `race_id` — occasionally **`null`** even on an otherwise complete,
///   fully-filled race (a genuine data-quality gap on their side, not
///   tied to fill status). A batch decode of `[PEResultRace]` fails
///   *atomically* if any single element's `raceId` were non-optional
///   and missing, so this must stay optional; `PuntersEdgeMapper`
///   synthesizes a stable fallback id from venue + race number + date.
/// - `raceName` — same story, confirmed live: occasionally **`null`**
///   on an otherwise normal result. `PuntersEdgeMapper` falls back to
///   "R{raceNumber}" so a batch decode can't fail over one missing name.
/// - `distanceM` — same story again, confirmed live: occasionally
///   **`null`**. `PuntersEdgeMapper` falls back to 0 (an obvious
///   placeholder in the UI, not a guessed real distance).
struct PEResultRace: Decodable {
    /// PuntersEdge race id; occasionally null (see the type doc).
    let raceId: String?
    /// Venue display name.
    let venue: String
    /// Stable venue slug, used in meeting keys. Null on some races (the
    /// provider's spec allows it); `PuntersEdgeMapper.venueSlug` then builds
    /// one from the name, so the race isn't dropped.
    let venueId: String?
    /// Race number at the meeting.
    let raceNumber: Int
    /// Race name; occasionally null.
    let raceName: String?
    /// Distance in metres; occasionally null.
    let distanceM: Int?
    /// Scheduled start time.
    let startTime: Date
    /// Country code, e.g. "AU" or "GB"; null is read as Australian.
    let country: String?
    /// The runners (see the type's doc for when this can be null).
    let runners: [PEResultRunner]?
    /// Finishers in order; always present.
    let placings: [PEPlacingEntry]
    /// Scratched runners.
    let deductions: [PEDeduction]?
}

/// One runner in a settled race's full field (`/results`).
struct PEResultRunner: Decodable {
    /// Horse name.
    let name: String
    /// Saddlecloth number.
    let number: Int
    /// PuntersEdge's results payload calls this "box", not "barrier" —
    /// confirmed live, unlike every other endpoint here.
    let box: Int?
    /// Jockey, if known.
    let jockey: String?
    /// Trainer, if known.
    let trainer: String?
    /// Finishing position, if the runner finished.
    let position: Int?
    /// "ran" or a scratching status; may be missing.
    let status: String?
    /// Starting price — the real, recorded market price at post time.
    /// Confirmed present on every runner that ran (null for scratchings),
    /// so this is genuine historical market data, not a live feed —
    /// exactly what lets a settled race still get a real market rank.
    let sp: Double?

    /// JSON keys (after snake-case conversion).
    enum CodingKeys: String, CodingKey { case name, number, box, jockey, trainer, position, status, sp }

    /// Decodes leniently where the feed is inconsistent (see `decodeLenientIntIfPresent`).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        number = try container.decode(Int.self, forKey: .number)
        box = try container.decodeLenientIntIfPresent(forKey: .box)
        jockey = try container.decodeIfPresent(String.self, forKey: .jockey)
        trainer = try container.decodeIfPresent(String.self, forKey: .trainer)
        position = try container.decodeLenientIntIfPresent(forKey: .position)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        sp = try container.decodeIfPresent(Double.self, forKey: .sp)
    }
}

/// Always present, even when `runners` is null — just name/number/
/// finishing position/starting price, no jockey/trainer/barrier.
struct PEPlacingEntry: Decodable {
    /// Horse name.
    let name: String
    /// Saddlecloth number.
    let number: Int
    /// Finishing position, if the runner finished.
    let position: Int
    /// Starting price (decimal odds), if recorded.
    let sp: Double?
}

/// A scratched runner, from the always-present `deductions` array —
/// used alongside `placings` when `runners` is null, since `placings`
/// alone only lists who actually finished, not who was scratched.
struct PEDeduction: Decodable {
    /// Horse name.
    let name: String
    /// Saddlecloth number.
    let number: Int
}

/// One bookmaker price.
struct PEPrice: Decodable {
    /// Decimal price.
    let price: Double
}

/// One runner from `/v1/racing/best-odds`, with its best prices.
struct PEBestOddsRunner: Decodable {
    /// Horse name.
    let name: String
    /// Saddlecloth number.
    let number: Int
    /// Barrier; decoded leniently (it may arrive as a string).
    let barrier: Int?
    /// Jockey, if known.
    let jockey: String?
    /// Trainer, if known.
    let trainer: String?
    /// Best win price across bookmakers.
    let bestWin: PEPrice?
    /// Best place price across bookmakers.
    let bestPlace: PEPrice?

    /// JSON keys (after snake-case conversion).
    enum CodingKeys: String, CodingKey { case name, number, barrier, jockey, trainer, bestWin, bestPlace }

    /// Decodes leniently where the feed is inconsistent (see `decodeLenientIntIfPresent`).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        number = try container.decode(Int.self, forKey: .number)
        barrier = try container.decodeLenientIntIfPresent(forKey: .barrier)
        jockey = try container.decodeIfPresent(String.self, forKey: .jockey)
        trainer = try container.decodeIfPresent(String.self, forKey: .trainer)
        bestWin = try container.decodeIfPresent(PEPrice.self, forKey: .bestWin)
        bestPlace = try container.decodeIfPresent(PEPrice.self, forKey: .bestPlace)
    }
}

/// One race from `/v1/racing/best-odds`.
struct PEBestOddsRace: Decodable {
    /// PuntersEdge race id.
    let raceId: String
    /// Venue name; with `raceNumber` and `startTime`, the fallback match
    /// for a race listed without this id (from the acceptance card).
    let venue: String?
    /// Race number at the meeting.
    let raceNumber: Int?
    /// Scheduled start.
    let startTime: Date?
    /// Country code; null while the meeting isn't confirmed.
    let country: String?
    /// The runners (see the type's doc for when this can be null).
    let runners: [PEBestOddsRunner]
}

/// A JSON array decoded one element at a time, skipping any element that
/// doesn't decode. Why: `/events` with `include_unresolved=true` lists
/// races whose meeting isn't confirmed yet, and this feed has already
/// surprised us with null fields several times; one odd race must not
/// make the whole day fail to load.
struct LossyArray<Element: Decodable>: Decodable {
    /// The elements that decoded, in order.
    let elements: [Element]
    /// How many rows the array held, skipped ones included. Why: paging
    /// stops at a short page, which must be judged on what was sent.
    let rowCount: Int

    /// - Parameter decoder: Must hold a JSON array.
    /// - Throws: `DecodingError` only when the value isn't an array.
    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        while !container.isAtEnd {
            if (try? container.decodeNil()) == true { continue }
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else if (try? container.decode(Skipped.self)) == nil {
                break // can't step past it; keep what decoded so far
            }
        }
        self.elements = elements
        rowCount = container.count ?? container.currentIndex
    }

    /// Steps over one element without reading it.
    private struct Skipped: Decodable {
        init(from decoder: Decoder) throws {}
    }
}
