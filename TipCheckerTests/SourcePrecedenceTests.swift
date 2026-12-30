// SourcePrecedenceTests.swift
// TipCheckerTests
//
// Tests for which result wins: one typed in Settle Result is never replaced
// by an automatic one.

import Foundation
import Testing
@testable import TipChecker

/// `ResultSource` precedence.
@MainActor
struct SourcePrecedenceTests {
    @Test func aTypedResultIsNeverReplacedAutomatically() {
        let record = TipRecord(
            raceId: "r", raceName: "R1", track: "Randwick", raceDate: TestData.raceDay, bucketIdentifier: "b",
            friendTipRunnerNumber: 2, friendTipRunnerName: "Runner 2", marketRankAtTip: 1, formRankAtTip: 1
        )
        record.applyManualResult(placings: [2, 5, 1], position: 1, scratched: false, fieldSize: 9)
        let feed = TestData.race(runners: [
            TestData.runner(1, position: 1, jockey: "J"),
            TestData.runner(2, position: 4, jockey: "J"),
            TestData.runner(5, position: 2, jockey: "J"),
        ])

        record.applyResult(from: feed)
        let reopened = TipRecord(
            raceId: "r", raceName: "R1", track: "Randwick", raceDate: TestData.raceDay, bucketIdentifier: "b",
            friendTipRunnerNumber: 2, friendTipRunnerName: "Runner 2", marketRankAtTip: 1, formRankAtTip: 1
        )
        reopened.applyResult(from: feed)
        record.merge(reopened, raceHasStarted: true)

        #expect(record.resultSource == .manual)
        #expect(record.actualPlacings == [2, 5, 1])
        #expect(record.finishingPosition == 1)
        #expect(record.fieldSizeAtJump == 9)
    }

    @Test func anAutomaticResultCanBeReplacedByANewerOne() {
        let record = TipRecord(
            raceId: "r", raceName: "R1", track: "Randwick", raceDate: TestData.raceDay, bucketIdentifier: "b",
            friendTipRunnerNumber: 2, friendTipRunnerName: "Runner 2", marketRankAtTip: 1, formRankAtTip: 1
        )
        record.applyResult(from: TestData.race(runners: [TestData.runner(2, position: 3)]))
        record.applyResult(from: TestData.race(runners: [TestData.runner(2, position: 1)]))
        #expect(record.resultSource == .puntersEdge)
        #expect(record.finishingPosition == 1)
    }
}
