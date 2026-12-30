// SettlementAndImportTests.swift
// TipCheckerTests
//
// Tests for TipRecordSettlementService and HistoricalImportService with a
// fake calendar provider and an in-memory store.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Auto-settlement of logged tips and import of historical base-rate races.
@MainActor
struct SettlementAndImportTests {
    private let yesterday = AUCalendar.calendar.date(byAdding: .day, value: -1, to: AUCalendar.sydneyNoon(for: .now)) ?? .now

    private func settledRace(track: String = "Randwick", date: Date) -> Race {
        TestData.race(track: track, date: date, runners: [
            TestData.runner(1, name: "Fast Lane", odds: 3.0, position: 2, jockey: "J"),
            TestData.runner(2, name: "Better Value", odds: 2.0, position: 1, jockey: "J"),
            TestData.runner(3, name: "Third Up", odds: 8.0, position: 3, jockey: "J"),
            TestData.runner(4, name: "Also Ran", odds: 20.0, position: 4, jockey: "J"),
            TestData.runner(5, name: "Tail End", odds: 30.0, position: 5, jockey: "J"),
        ])
    }

    private func meeting(_ races: [Race]) -> Meeting {
        Meeting(id: "m", track: races[0].track, state: nil, country: "AU", date: races[0].startTime, races: races)
    }

    private func tip(_ name: String, track: String = "Randwick", date: Date) -> TipRecord {
        TipRecord(raceId: "live-id", raceName: "R1", track: track, raceDate: date, bucketIdentifier: "handicapped|small|mile",
                  friendTipRunnerNumber: 1, friendTipRunnerName: name, marketRankAtTip: 2, formRankAtTip: 1)
    }

    @Test func outstandingTipFromAPastDayIsSettledByTrackAndName() async throws {
        // Keep the container alive: a context whose container is freed traps.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let record = tip("Fast Lane", date: yesterday)
        context.insert(record)
        let provider = FakeCalendarProvider(meetings: [meeting([settledRace(date: yesterday)])])

        let summary = await TipRecordSettlementService.settleOutstanding(provider: provider, into: context)

        #expect(summary.recordsSettled == 1)
        #expect(summary.tipsChecked == 1)
        #expect(record.actualPlacings == [2, 1, 3])
        #expect(record.finishingPosition == 2)
        #expect(record.fieldSizeAtJump == 5)
        #expect(record.friendTipWon == false)
        #expect(record.friendTipPlaced == true)
    }

    @Test func tipIsNotSettledFromARaceWithoutTheTippedRunner() async {
        // Keep the container alive: a context whose container is freed traps.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let record = tip("Not In This Race", date: yesterday)
        context.insert(record)
        let provider = FakeCalendarProvider(meetings: [meeting([settledRace(date: yesterday)])])

        let summary = await TipRecordSettlementService.settleOutstanding(provider: provider, into: context)

        #expect(summary.recordsSettled == 0)
        #expect(!record.isSettled)
    }

    @Test func todaysTipsAreNotCheckedYet() async {
        // Keep the container alive: a context whose container is freed traps.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(tip("Fast Lane", date: .now))
        let provider = FakeCalendarProvider(meetings: [])

        _ = await TipRecordSettlementService.settleOutstanding(provider: provider, into: context)

        #expect(provider.requestedDays.isEmpty)
    }

    @Test func importKeepsWhitelistedTracksRecordsWinnerRankAndSkipsDuplicates() async throws {
        // Keep the container alive: a context whose container is freed traps.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let provider = FakeCalendarProvider(meetings: [
            meeting([settledRace(track: "Randwick", date: yesterday)]),
            meeting([settledRace(track: "Bendigo", date: yesterday)]),
        ])

        let first = await HistoricalImportService.importFromCalendar(
            provider: provider, daysBack: 2, trackWhitelist: ["randwick"], into: context)

        #expect(first.daysScanned == 2)
        #expect(first.racesImported == 1)
        #expect(first.racesSkipped == 1) // same race served again for day 2
        let stored = try context.fetch(FetchDescriptor<HistoricalRaceResult>())
        #expect(stored.map(\.track) == ["Randwick"])
        #expect(stored.first?.winningMarketRank == 1) // winner was the $2.00 favourite
        #expect(stored.first?.fieldSize == 5)
    }

    @Test func importCountsDaysBackInSydneyTime() async {
        let container = PersistenceController.makeInMemoryContainer()
        let provider = FakeCalendarProvider(meetings: [])
        // 00:30 on 23 Oct in Sydney, but still 22 Oct in Brisbane or UTC.
        let justAfterSydneyMidnight = Date(timeIntervalSince1970: 1_792_675_800)

        _ = await HistoricalImportService.importFromCalendar(
            provider: provider, daysBack: 1, into: container.mainContext, now: justAfterSydneyMidnight)

        let day = provider.requestedDays.first.map { AUCalendar.dayFormatter("yyyy-MM-dd").string(from: $0) }
        #expect(day == "2026-10-22")
    }
}
