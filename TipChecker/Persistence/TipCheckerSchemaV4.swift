// TipCheckerSchemaV4.swift
// TipChecker · Persistence
//
// Frozen copy of schema version 4, kept only so stores written by older
// builds can be migrated. Never edit.

import Foundation
import SwiftData

/// Frozen copy of the version 4 schema, exactly as it shipped. Stores
/// written by V4 builds are matched against these types, so they must
/// never change again — edit the live `TipRecord` / `HistoricalRaceResult`
/// and add a new schema version instead. Only stored properties matter
/// here; behaviour lives on the live models.
enum TipCheckerSchemaV4: VersionedSchema {
    /// Version 4.0.0.
    static let versionIdentifier = Schema.Version(4, 0, 0)
    /// The frozen V4 model classes below.
    static var models: [any PersistentModel.Type] {
        [TipRecord.self, HistoricalRaceResult.self]
    }

    /// V4 shape of `TipRecord` (before the V5 race number and starting-price flag).
    /// Properties mirror the live model; see it for their meaning.
    @Model
    final class TipRecord {
        /// Random identifier assigned when the tip was logged.
        var id: UUID
        /// Provider race id.
        var raceId: String
        /// Race name.
        var raceName: String
        /// Venue name.
        var track: String
        /// Race start time.
        var raceDate: Date
        /// `RaceBucketKey.stableIdentifier` of the race.
        var bucketIdentifier: String
        /// Saddlecloth number of the friend's tip.
        var friendTipRunnerNumber: Int
        /// Name of the friend's tip.
        var friendTipRunnerName: String
        /// 1-based market rank of the friend's tip; nil if odds weren't available.
        var marketRankAtTip: Int?
        /// 1-based form rank of the friend's tip; nil if form wasn't available.
        var formRankAtTip: Int?
        /// Runner number ranked #1 in the market.
        var marketFavouriteRunnerNumber: Int?
        /// Runner number ranked #1 on form.
        var formFavouriteRunnerNumber: Int?
        /// Every runner's name by number, for Settle Result.
        var fieldRunnerNamesByNumber: [Int: String] = [:]
        /// First three placegetters (runner numbers); empty until settled.
        var actualPlacings: [Int]
        /// Official finishing position of the tip; nil if unknown.
        var finishingPosition: Int? = nil
        /// Runners at the jump, after scratchings; nil if unknown.
        var fieldSizeAtJump: Int? = nil
        /// True when the tip was scratched (void). Added in V3.
        var tipScratched: Bool = false
        /// Decimal win odds of the tip when chosen. Added in V4, as are the rest.
        var tipOddsAtTip: Double? = nil
        /// Margin-free chance from those odds.
        var tipMarketProbabilityAtTip: Double? = nil
        /// `MarketPrice.Source` raw value of the odds.
        var tipOddsSourceRaw: String? = nil
        /// The market favourite's official position.
        var marketFavouritePosition: Int? = nil
        /// The form favourite's official position.
        var formFavouritePosition: Int? = nil
        /// True when the market favourite was scratched.
        var marketFavouriteScratched: Bool = false
        /// True when the form favourite was scratched.
        var formFavouriteScratched: Bool = false
        /// `ResultSource` raw value of the result.
        var resultSourceRaw: String? = nil
        /// Optional free-text notes typed in Settle Result.
        var notes: String?
        /// When the tip was first logged.
        var createdAt: Date

        /// Minimal initialiser; only migration tests create V4 records.
        init(
            raceId: String,
            raceName: String,
            track: String,
            raceDate: Date,
            bucketIdentifier: String,
            friendTipRunnerNumber: Int,
            friendTipRunnerName: String,
            actualPlacings: [Int] = []
        ) {
            self.id = UUID()
            self.raceId = raceId
            self.raceName = raceName
            self.track = track
            self.raceDate = raceDate
            self.bucketIdentifier = bucketIdentifier
            self.friendTipRunnerNumber = friendTipRunnerNumber
            self.friendTipRunnerName = friendTipRunnerName
            self.actualPlacings = actualPlacings
            self.createdAt = .now
        }
    }

    /// V4 shape of `HistoricalRaceResult`, unchanged since V1 and identical
    /// to the live model's stored properties. See the live model for their meaning.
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
        /// `RaceType` raw value.
        var raceTypeRaw: String
        /// `RaceGrade` raw value.
        var gradeRaw: String
        /// Distance in metres.
        var distanceMetres: Int
        /// Runners that started (scratchings excluded).
        var fieldSize: Int
        /// Bucket the race was classified into at import.
        var bucketIdentifier: String
        /// 1-based pre-race market rank of the winner (1 = favourite won).
        var winningMarketRank: Int
        /// When this row was imported.
        var importedAt: Date
        /// Free-text provenance of the row.
        var sourceNote: String?

        /// Placeholder initialiser required by `@Model`; not used to create real data.
        init() {
            self.id = UUID()
            self.raceDate = .now
            self.track = ""
            self.raceName = ""
            self.raceTypeRaw = ""
            self.gradeRaw = ""
            self.distanceMetres = 0
            self.fieldSize = 0
            self.bucketIdentifier = ""
            self.winningMarketRank = 0
            self.importedAt = .now
        }
    }
}
