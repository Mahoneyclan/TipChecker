// HistoricalRaceResult.swift
// TipChecker · Models/Persistence
//
// SwiftData model for one past race used to build reference-class
// base rates (how often the favourite wins in races like this one).

import Foundation
import SwiftData

/// One historically imported settled race (any grade, from the tracks in
/// `AppPreferences.trackWhitelist`), reduced to exactly
/// what the base-rate engine needs: which bucket it falls in, and where
/// the actual winner ranked in the pre-race market. Imported in bulk via
/// `HistoricalImportService`, never written by the live pipeline.
///
/// - Important: Stored properties are part of `TipCheckerSchemaV3`. Any
///   change needs a new `VersionedSchema` and a migration stage in
///   `PersistenceController.swift`.
@Model
final class HistoricalRaceResult {
    /// Random identifier assigned at import.
    var id: UUID
    /// Race start time.
    var raceDate: Date
    /// Venue name.
    var track: String
    /// Race name; part of the de-duplication key with date and track.
    var raceName: String
    /// `RaceType` raw value; read through `raceType`.
    var raceTypeRaw: String
    /// `RaceGrade` raw value; read through `grade`.
    var gradeRaw: String
    /// Distance in metres.
    var distanceMetres: Int
    /// Runners that started (scratchings excluded).
    var fieldSize: Int

    /// Bucket this race was classified into at import time, via
    /// `RaceClassifier` — the same function the live pipeline uses.
    var bucketIdentifier: String

    /// 1-based pre-race market rank of the actual winner (1 = favourite
    /// won, 2 = second-favourite won, 3 = third-favourite won, etc.).
    /// This is the one number the whole base-rate engine is built on.
    var winningMarketRank: Int

    /// When this row was imported.
    var importedAt: Date
    /// Free-text provenance, e.g. "Auto-imported from PuntersEdge settled results".
    var sourceNote: String?

    /// Creates a result and classifies it into its bucket immediately.
    ///
    /// - Parameters:
    ///   - raceDate: Race start time.
    ///   - track: Venue name.
    ///   - raceName: Race name.
    ///   - raceType: Weight conditions (stored as its raw value).
    ///   - grade: Race grade (stored as its raw value).
    ///   - distanceMetres: Distance in metres.
    ///   - fieldSize: Starters, after scratchings.
    ///   - winningMarketRank: The winner's pre-race market rank (1 = favourite).
    ///   - sourceNote: Optional provenance text.
    init(
        raceDate: Date,
        track: String,
        raceName: String,
        raceType: RaceType,
        grade: RaceGrade,
        distanceMetres: Int,
        fieldSize: Int,
        winningMarketRank: Int,
        sourceNote: String? = nil
    ) {
        self.id = UUID()
        self.raceDate = raceDate
        self.track = track
        self.raceName = raceName
        self.raceTypeRaw = raceType.rawValue
        self.gradeRaw = grade.rawValue
        self.distanceMetres = distanceMetres
        self.fieldSize = fieldSize
        self.bucketIdentifier = RaceClassifier.bucket(
            raceType: raceType,
            fieldSize: fieldSize,
            distanceMetres: distanceMetres
        ).stableIdentifier
        self.winningMarketRank = winningMarketRank
        self.importedAt = .now
        self.sourceNote = sourceNote
    }

    /// Typed `raceTypeRaw`; falls back to `.unclassified` if the stored
    /// value is unrecognised (it is still bucketed with handicaps).
    var raceType: RaceType { RaceType(rawValue: raceTypeRaw) ?? .unclassified }
    /// Typed `gradeRaw`; falls back to `.ungraded` if the stored value is unrecognised.
    var grade: RaceGrade { RaceGrade(rawValue: gradeRaw) ?? .ungraded }
}
