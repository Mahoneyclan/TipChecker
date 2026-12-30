// PlaceResultTests.swift
// TipCheckerTests
//
// Tests for TipRecord's win/place rules and the V1 → V2 schema migration.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Place rules by field size, dead heats, legacy records and migration of V1 stores.
struct PlaceResultTests {
    @Test(arguments: [
        // Under 5 runners: no place result at all.
        (4, 1, nil), (4, 2, nil), (4, 3, nil), (4, 4, nil),
        // 5–7 runners: two places.
        (5, 1, true), (5, 2, true), (5, 3, false), (5, 4, false),
        (7, 1, true), (7, 2, true), (7, 3, false), (7, 4, false),
        // 8+ runners: three places.
        (8, 1, true), (8, 2, true), (8, 3, true), (8, 4, false),
        (16, 1, true), (16, 2, true), (16, 3, true), (16, 4, false),
    ] as [(Int, Int, Bool?)])
    func placedRule(fieldSize: Int, position: Int, expected: Bool?) {
        #expect(TipRecord.placed(finishingPosition: position, fieldSize: fieldSize) == expected)
    }

    /// Two runners dead-heating for 3rd both get position 3, so both
    /// place in an 8-runner field and neither does in a 7-runner one.
    @Test func deadHeatSharesThePosition() {
        #expect(TipRecord.placed(finishingPosition: 3, fieldSize: 8) == true)
        #expect(TipRecord.placed(finishingPosition: 3, fieldSize: 7) == false)
    }

    /// A dead heat for 1st: the other runner is listed first in
    /// `actualPlacings`, but the tip's own position says it won.
    @Test func deadHeatForFirstCountsAsAWin() {
        let record = makeRecord()
        record.actualPlacings = [3, 7, 1]
        record.finishingPosition = 1
        record.fieldSizeAtJump = 10
        #expect(record.friendTipWon == true)
        #expect(record.friendTipPlaced == true)
    }

    @Test func missingDataGivesNoPlaceResult() {
        #expect(TipRecord.placed(finishingPosition: nil, fieldSize: 10) == nil)
        #expect(TipRecord.placed(finishingPosition: 2, fieldSize: nil) == nil)
        #expect(TipRecord.placed(finishingPosition: nil, fieldSize: nil) == nil)
    }

    /// A record settled before place results existed still works out its
    /// win from `actualPlacings`, and has no place result.
    @Test func legacyRecordFallsBackToPlacingsForTheWin() {
        let record = makeRecord()
        record.actualPlacings = [7, 3, 1]
        #expect(record.friendTipWon == true)
        #expect(record.friendTipPlaced == nil)
    }

    /// Writes records with the frozen V1 schema to an on-disk store, then
    /// reopens it through the app's real schema + migration plan.
    @Test func v1RecordsLoadAfterMigrationWithNoPlaceResult() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("v1.store")

        do {
            let v1Schema = Schema(versionedSchema: TipCheckerSchemaV1.self)
            let v1Container = try ModelContainer(for: v1Schema, configurations: [ModelConfiguration(schema: v1Schema, url: url)])
            let context = ModelContext(v1Container)
            context.insert(TipCheckerSchemaV1.TipRecord(
                raceId: "settled", raceName: "R5", track: "Rosehill", raceDate: .now, bucketIdentifier: "x",
                friendTipRunnerNumber: 7, friendTipRunnerName: "Transcend", actualPlacings: [2, 7, 4]
            ))
            context.insert(TipCheckerSchemaV1.TipRecord(
                raceId: "open", raceName: "R6", track: "Rosehill", raceDate: .now, bucketIdentifier: "x",
                friendTipRunnerNumber: 3, friendTipRunnerName: "Other"
            ))
            try context.save()
        }

        let schema = PersistenceController.schema
        let container = try ModelContainer(
            for: schema,
            migrationPlan: TipCheckerMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url)]
        )
        let records = try ModelContext(container).fetch(FetchDescriptor<TipRecord>(sortBy: [SortDescriptor(\.raceId)]))

        #expect(records.count == 2)
        let settled = try #require(records.first { $0.raceId == "settled" })
        #expect(settled.actualPlacings == [2, 7, 4])
        #expect(settled.finishingPosition == nil)
        #expect(settled.fieldSizeAtJump == nil)
        #expect(settled.friendTipWon == false)
        #expect(settled.friendTipPlaced == nil) // shows "—"
    }

    private func makeRecord() -> TipRecord {
        TipRecord(
            raceId: "r1", raceName: "R1", track: "Randwick", raceDate: .now, bucketIdentifier: "x",
            friendTipRunnerNumber: 7, friendTipRunnerName: "Transcend",
            marketRankAtTip: nil, formRankAtTip: nil
        )
    }
}
