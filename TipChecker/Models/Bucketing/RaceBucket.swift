// RaceBucket.swift
// TipChecker · Models/Bucketing
//
// Reference-class buckets (weighting class × field size × distance) and
// the single classifier that assigns races to them.

import Foundation

/// Field-size band.
///
/// - Important: Raw values are part of stored `bucketIdentifier`s — never rename.
enum FieldSizeBucket: String, Codable, CaseIterable, Comparable {
    /// Fewer than 8 runners.
    case small
    /// 8 to 12 runners.
    case medium
    /// 13 or more runners.
    case large

    /// - Parameter fieldSize: Starters after scratchings.
    /// - Returns: The band for that many runners (under 8 counts as small).
    static func classify(fieldSize: Int) -> FieldSizeBucket {
        switch fieldSize {
        case ..<8: return .small
        case 8...12: return .medium
        default: return .large
        }
    }

    /// Label shown in the reference-class line.
    var displayName: String {
        switch self {
        case .small: return "Small field (≤7)"
        case .medium: return "Medium field (8–12)"
        case .large: return "Large field (13+)"
        }
    }

    private var sortOrder: Int {
        switch self {
        case .small: return 0
        case .medium: return 1
        case .large: return 2
        }
    }

    /// Orders small < medium < large.
    static func < (lhs: FieldSizeBucket, rhs: FieldSizeBucket) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

/// Distance band.
///
/// - Important: Raw values are part of stored `bucketIdentifier`s — never rename.
enum DistanceBucket: String, Codable, CaseIterable, Comparable {
    /// Up to 1,400 m.
    case sprint
    /// 1,401 to 1,800 m.
    case mile
    /// 1,801 to 2,200 m.
    case middle
    /// Over 2,200 m.
    case staying

    /// - Parameter distanceMetres: Race distance in metres.
    /// - Returns: The band for that distance.
    static func classify(distanceMetres: Int) -> DistanceBucket {
        switch distanceMetres {
        case ..<1401: return .sprint
        case 1401...1800: return .mile
        case 1801...2200: return .middle
        default: return .staying
        }
    }

    /// Label shown in the reference-class line.
    var displayName: String {
        switch self {
        case .sprint: return "Sprint (≤1400m)"
        case .mile: return "Mile (1401–1800m)"
        case .middle: return "Middle (1801–2200m)"
        case .staying: return "Staying (>2200m)"
        }
    }

    private var sortOrder: Int {
        switch self {
        case .sprint: return 0
        case .mile: return 1
        case .middle: return 2
        case .staying: return 3
        }
    }

    /// Orders sprint < mile < middle < staying.
    static func < (lhs: DistanceBucket, rhs: DistanceBucket) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

/// The composite key the reference-class base-rate engine groups races by.
///
/// This is deliberately a plain, hashable value type with no persistence
/// or networking dependency, so it can be constructed identically by the
/// historical importer and by the live race pipeline. `RaceClassifier`
/// is the single place that turns raw race attributes into one of these —
/// nothing else should build a `RaceBucketKey` by hand.
struct RaceBucketKey: Codable, Hashable {
    /// Weight-for-age style versus handicap.
    let weightingClass: RaceType.WeightingClass
    /// Field-size band.
    let fieldSizeBucket: FieldSizeBucket
    /// Distance band.
    let distanceBucket: DistanceBucket

    /// `"weightingClass|fieldSize|distance"`, e.g. `"handicapped|medium|mile"`.
    ///
    /// - Important: Persisted on `TipRecord` and `HistoricalRaceResult`; the format
    ///   must never change.
    var stableIdentifier: String {
        "\(weightingClass.rawValue)|\(fieldSizeBucket.rawValue)|\(distanceBucket.rawValue)"
    }

    /// Human-readable bucket name, e.g. "Handicap · Medium field (8–12) · Mile (1401–1800m)".
    var displayName: String {
        let weightPart = weightingClass == .weightConstrained ? "WFA/SW" : "Handicap"
        return "\(weightPart) · \(fieldSizeBucket.displayName) · \(distanceBucket.displayName)"
    }
}

/// Single shared entry point for classifying a race into a reference-class
/// bucket. `HistoricalImportService` calls this when ingesting past results
/// and the live scoring pipeline calls it when analysing today's race —
/// using anything else here would let the two classifications drift apart.
enum RaceClassifier {
    /// - Parameters:
    ///   - raceType: Race conditions.
    ///   - fieldSize: Starters after scratchings.
    ///   - distanceMetres: Distance in metres.
    /// - Returns: The race's bucket key.
    static func bucket(raceType: RaceType, fieldSize: Int, distanceMetres: Int) -> RaceBucketKey {
        RaceBucketKey(
            weightingClass: raceType.weightingClass,
            fieldSizeBucket: .classify(fieldSize: fieldSize),
            distanceBucket: .classify(distanceMetres: distanceMetres)
        )
    }
}
