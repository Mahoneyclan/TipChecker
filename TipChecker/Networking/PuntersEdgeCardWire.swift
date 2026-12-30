// PuntersEdgeCardWire.swift
// TipChecker · Networking
//
// Decodable shapes for PuntersEdge's acceptance card (`/v1/racing/acceptances`)
// and field form (`/v1/racing/form`). Only the fields the app uses are
// decoded; snake_case keys are converted by the client's decoder.

import Foundation

// MARK: - Acceptance card

/// One day's Australian thoroughbred card as Racing Australia publishes it.
struct PEAcceptances: Decodable {
    /// Sydney meeting day, `yyyy-MM-dd`.
    let date: String
    /// Every meeting on the day; a meeting that fails to decode is skipped.
    let meetings: LossyArray<PEAcceptanceMeeting>
}

/// One meeting on the acceptance card.
struct PEAcceptanceMeeting: Decodable {
    /// Venue name, e.g. "Grafton".
    let venue: String
    /// Races at the meeting; one that fails to decode is skipped.
    let races: LossyArray<PEAcceptanceRace>
}

/// One race on the acceptance card.
struct PEAcceptanceRace: Decodable {
    /// Race number at the meeting.
    let raceNumber: Int
    /// PuntersEdge race id; nil until a bookmaker lists the race (about 16
    /// hours before the jump).
    let raceId: String?
    /// Official race name.
    let raceName: String?
    /// Start time as the venue's local clock time, e.g. "2:45PM". The card
    /// carries no time zone; see `PuntersEdgeCardMapper.startTime`.
    let startTimeLocal: String?
    /// Distance in metres.
    let distanceM: Int?
    /// Class text, e.g. "BenchMark 66".
    let raceClass: String?
    /// The conditions line, e.g. "BenchMark 66, Handicap, …".
    let conditions: String?
    /// Accepted runners in saddlecloth order.
    let runners: LossyArray<PEAcceptanceRunner>
}

/// One accepted runner.
struct PEAcceptanceRunner: Decodable {
    /// Saddlecloth number.
    let number: Int
    /// Horse name.
    let runnerName: String
    /// Barrier, if drawn.
    let barrier: Int?
    /// Jockey, if named.
    let jockey: String?
    /// Trainer.
    let trainer: String?
    /// True once Racing Australia lists it as scratched.
    let scratched: Bool?
    /// True for an emergency, which runs only if promoted.
    let emergency: Bool?
}

// MARK: - Field form

/// Every runner in one race with its recent runs, as of the race's start.
struct PEFieldForm: Decodable {
    /// The race's runners; one that fails to decode is skipped.
    let runners: LossyArray<PEFormRunner>
}

/// One runner in a field-form answer.
struct PEFormRunner: Decodable {
    /// Saddlecloth number.
    let number: Int
    /// Horse name.
    let name: String
    /// Starts, wins and places over every run PuntersEdge holds.
    let stats: PEFormStats?
    /// Newest runs first, scratchings included (see `PEFormRun.status`).
    let runs: [PEFormRun]?
}

/// A runner's summary counts.
struct PEFormStats: Decodable {
    /// Starts (runs, not scratchings).
    let starts: Int
    /// Wins.
    let wins: Int
    /// Top-three finishes, wins included.
    let places: Int
}

/// One past run.
struct PEFormRun: Decodable {
    /// Start time of that race.
    let startTime: Date?
    /// Venue.
    let venue: String?
    /// Race name.
    let raceName: String?
    /// Distance in metres.
    let distanceM: Int?
    /// Class text, if known.
    let raceClass: String?
    /// Track condition, e.g. "Soft (5)".
    let trackCondition: String?
    /// Finishing position; nil when it didn't run.
    let position: Int?
    /// "ran", "scratched" and so on; only "ran" counts as a past run.
    let status: String?
    /// Beaten margin, e.g. "1.8L".
    let margin: String?
    /// Official starting price.
    let sp: Double?
    /// Starters in that race.
    let fieldSize: Int?
    /// Barrier that day.
    let box: Int?
    /// Jockey that day.
    let jockey: String?
    /// Weight carried, kg.
    let weightKg: Double?
}
