// RaceType.swift
// TipChecker · Models/Domain
//
// Race conditions and grades, plus the coarse weighting class the
// reference-class engine groups races by.

import Foundation

/// Weight conditions a race is run under.
///
/// - Important: Raw values are stored in SwiftData
///   (`HistoricalRaceResult.raceTypeRaw`) and in the on-disk results cache —
///   never rename them.
enum RaceType: String, Codable, CaseIterable, Identifiable {
    /// Weight for Age: weights set by age and sex only.
    case weightForAge = "WFA"
    /// Set Weights: everyone carries the same base weight (sex allowances aside).
    case setWeights = "SW"
    /// Set Weights plus penalties for recent wins.
    case setWeightsPenalties = "SWP"
    /// Handicap: weights set by rating to even the field out.
    case handicap = "HCP"
    /// Quality: a handicap with a narrow weight range, treated as weight-constrained.
    case quality = "QLT"
    /// Group-level handicap.
    case groupHandicap = "GHCP"
    /// The provider's text didn't say (common for past races, which only
    /// have a name). Shown honestly, but bucketed with handicaps so the
    /// base-rate history keeps its sample size (owner decision 2026-10-23).
    case unclassified = "UNK"

    /// `Identifiable` conformance for pickers and lists.
    var id: String { rawValue }

    /// Human-readable label shown in race summaries.
    var displayName: String {
        switch self {
        case .weightForAge: return "Weight for Age"
        case .setWeights: return "Set Weights"
        case .setWeightsPenalties: return "Set Weights + Penalties"
        case .handicap: return "Handicap"
        case .quality: return "Quality"
        case .groupHandicap: return "Group Handicap"
        case .unclassified: return "Unclassified"
        }
    }

    /// Collapses the fine-grained conditions into the two buckets the
    /// reference-class engine reasons about. WFA/SW/SWP/Quality races
    /// constrain weight far more tightly than handicaps, so they behave
    /// like a different population for favourite strike-rate purposes.
    var weightingClass: WeightingClass {
        switch self {
        case .weightForAge, .setWeights, .setWeightsPenalties, .quality:
            return .weightConstrained
        case .handicap, .groupHandicap, .unclassified:
            return .handicapped
        }
    }

    /// The two populations the reference-class engine compares favourites within.
    ///
    /// - Important: Raw values are the first part of every stored
    ///   `bucketIdentifier` — never rename them.
    enum WeightingClass: String, Codable {
        /// Weight for Age, Set Weights (± penalties) and Quality races.
        case weightConstrained
        /// Handicaps, Group handicaps and unclassified races (see `RaceType.unclassified`).
        case handicapped
    }
}

/// Race grade (Group 1 down to ungraded).
///
/// - Important: Raw values are stored in SwiftData
///   (`HistoricalRaceResult.gradeRaw`) and in the on-disk results cache —
///   never rename them.
enum RaceGrade: String, Codable, CaseIterable, Identifiable {
    /// Group 1: the top level of black-type racing.
    case group1 = "Group 1"
    /// Group 2.
    case group2 = "Group 2"
    /// Group 3.
    case group3 = "Group 3"
    /// Listed: black-type, below Group 3.
    case listed = "Listed"
    /// Not a black-type race (also the fallback when no grade is given).
    case ungraded = "Ungraded"

    /// `Identifiable` conformance for pickers and lists.
    var id: String { rawValue }
}
