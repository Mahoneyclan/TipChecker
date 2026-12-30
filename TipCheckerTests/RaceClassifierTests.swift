// RaceClassifierTests.swift
// TipCheckerTests
//
// Tests for RaceClassifier and the bucket boundaries.

import Testing
@testable import TipChecker

/// Bucket determinism, weighting classes, and field-size/distance boundaries.
struct RaceClassifierTests {
    @Test func sameInputsAlwaysProduceSameBucket() {
        let a = RaceClassifier.bucket(raceType: .weightForAge, fieldSize: 10, distanceMetres: 1200)
        let b = RaceClassifier.bucket(raceType: .weightForAge, fieldSize: 10, distanceMetres: 1200)
        #expect(a == b)
        #expect(a.stableIdentifier == b.stableIdentifier)
    }

    @Test func handicapAndWFACollapseIntoDifferentWeightingClasses() {
        let wfa = RaceClassifier.bucket(raceType: .weightForAge, fieldSize: 10, distanceMetres: 1200)
        let handicap = RaceClassifier.bucket(raceType: .handicap, fieldSize: 10, distanceMetres: 1200)
        #expect(wfa.weightingClass == .weightConstrained)
        #expect(handicap.weightingClass == .handicapped)
        #expect(wfa != handicap)
    }

    @Test func fieldSizeBucketBoundaries() {
        #expect(FieldSizeBucket.classify(fieldSize: 7) == .small)
        #expect(FieldSizeBucket.classify(fieldSize: 8) == .medium)
        #expect(FieldSizeBucket.classify(fieldSize: 12) == .medium)
        #expect(FieldSizeBucket.classify(fieldSize: 13) == .large)
    }

    @Test func distanceBucketBoundaries() {
        #expect(DistanceBucket.classify(distanceMetres: 1400) == .sprint)
        #expect(DistanceBucket.classify(distanceMetres: 1401) == .mile)
        #expect(DistanceBucket.classify(distanceMetres: 1800) == .mile)
        #expect(DistanceBucket.classify(distanceMetres: 2201) == .staying)
    }

    @Test func unclassifiedRacesShareTheHandicapBucket() {
        #expect(RaceType.unclassified.displayName == "Unclassified")
        #expect(RaceClassifier.bucket(raceType: .unclassified, fieldSize: 10, distanceMetres: 1600)
                == RaceClassifier.bucket(raceType: .handicap, fieldSize: 10, distanceMetres: 1600))
    }
}
