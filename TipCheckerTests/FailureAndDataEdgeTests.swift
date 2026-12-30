// FailureAndDataEdgeTests.swift
// TipCheckerTests
//
// Tests that failures are reported rather than passed off as "no data", and
// that odd provider data (no venue, no distance, unknown race type) is
// handled safely.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Failed lookups and imports are reported; odd data doesn't skew results.
@MainActor
struct FailureAndDataEdgeTests {
    private let yesterday = AUCalendar.calendar.date(byAdding: .day, value: -1, to: AUCalendar.sydneyNoon(for: .now)) ?? .now

    private func race(distance: Int = 1600) -> Race {
        TestData.race(distance: distance, date: yesterday, runners: [
            TestData.runner(1, name: "Fast Lane", odds: 3.0, position: 1, jockey: "J"),
            TestData.runner(2, name: "Better Value", odds: 2.0, position: 2, jockey: "J"),
        ])
    }

    // MARK: - Failures are reported

    @Test func aFormLookupThatCannotReachPuntersEdgeThrowsInsteadOfReturningNoForm() async {
        let session = StubURLProtocol.makeSession { request in
            StubURLProtocol.respond(to: request, status: 429, data: Data(#"{"detail":"out of credits"}"#.utf8))
        }
        let client = PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
            apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
            usageMeter: UsageBox().meter, now: { .now }
        )
        await #expect(throws: NetworkError.self) {
            try await client.formRecords(for: TestData.race(runners: [TestData.runner(1, name: "Giles")]))
        }
    }

    @Test func importCountsDaysThatFailedAndSaysSo() async {
        let container = PersistenceController.makeInMemoryContainer()
        let summary = await HistoricalImportService.importFromCalendar(
            provider: FailingCalendarProvider(), daysBack: 3, into: container.mainContext)
        #expect(summary.daysScanned == 0)
        #expect(summary.daysFailed == 3)
        #expect(summary.message.contains("3 days couldn't be fetched"))
    }

    @Test func aSuccessfulImportMessageMentionsNoFailures() {
        let summary = HistoricalImportService.AutoImportSummary(
            daysScanned: 14, daysFailed: 0, racesImported: 5, racesSkipped: 1, firstError: nil, saveError: nil)
        #expect(summary.message == "Scanned 14 days: imported 5 races (1 skipped).")
    }

    // MARK: - Odd provider data

    @Test func anUnknownDistanceHasNoDistanceBandAndScoresNeutral() {
        #expect(race(distance: 0).knownDistanceBucket == nil)
        #expect(race(distance: 1200).knownDistanceBucket == .sprint)
        let runs = [PastRun(date: yesterday, raceName: "R", raceClass: nil, distanceMetres: 1200, trackCondition: nil,
                            position: 1, starters: 8, margin: nil, weight: nil, barrier: nil, jockey: nil,
                            startingPrice: nil, trackName: "Randwick")]
        #expect(FormScoreEngine.distanceSuitabilityDetail(runs, currentBucket: nil).rate == 0.5)
    }

    @Test func importSkipsRacesWithAnUnknownDistance() async throws {
        let container = PersistenceController.makeInMemoryContainer()
        let meeting = Meeting(id: "m", track: "Randwick", state: nil, country: "AU", date: yesterday, races: [race(distance: 0)])
        let summary = await HistoricalImportService.importFromCalendar(
            provider: FakeCalendarProvider(meetings: [meeting]), daysBack: 1, into: container.mainContext)
        #expect(summary.racesImported == 0)
        #expect(summary.racesSkipped == 1)
    }

    @Test func anUnrecognisedStoredRaceTypeReadsAsUnclassified() {
        let result = HistoricalRaceResult(
            raceDate: yesterday, track: "Randwick", raceName: "R1", raceType: .handicap, grade: .ungraded,
            distanceMetres: 1200, fieldSize: 8, winningMarketRank: 1)
        result.raceTypeRaw = "SOMETHING-NEW"
        #expect(result.raceType == .unclassified)
    }
}

/// Calendar provider that fails every day, like being offline.
private struct FailingCalendarProvider: RaceCalendarProviding {
    func meetings(on date: Date) async throws -> [Meeting] {
        throw NetworkError.invalidResponse
    }
}
