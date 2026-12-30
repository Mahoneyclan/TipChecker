// TipFormListViewModelTests.swift
// TipCheckerTests
//
// Tests for the Tipster tab's loading rules and the stub race it builds
// from a logged tip.

import Foundation
import Testing
@testable import TipChecker

/// Tipster loads once, retries after a failure, and rebuilds the field.
@MainActor
struct TipFormListViewModelTests {
    private func record(field: [Int: String] = [1: "Fast Lane", 2: "Better Value"]) -> TipRecord {
        TipRecord(
            raceId: "r1", raceName: "R1", track: "Randwick", raceDate: TestData.raceDay,
            bucketIdentifier: "handicapped|medium|sprint", friendTipRunnerNumber: 2,
            friendTipRunnerName: "Better Value", marketRankAtTip: 1, formRankAtTip: 1,
            fieldRunnerNamesByNumber: field
        )
    }

    // MARK: - Stub race

    @Test func stubRaceAlwaysIncludesTheTippedRunner() {
        let race = TipFormStubRace.make(from: record(field: [:]))
        #expect(race.runners.map(\.name) == ["Better Value"])
        #expect(race.startTime == TestData.raceDay)
    }

    @Test func stubRaceUsesTheSavedField() {
        let race = TipFormStubRace.make(from: record())
        #expect(Set(race.runners.map(\.number)) == [1, 2])
        #expect(race.runners.allSatisfy { !$0.scratched && $0.form == nil })
    }

    @Test func distanceBucketIsReadFromTheIdentifierWithAMileFallback() {
        #expect(TipFormStubRace.distanceBucket(from: "handicapped|medium|sprint") == .sprint)
        #expect(TipFormStubRace.distanceBucket(from: "garbage") == .mile)
    }

    // MARK: - Loading

    @Test func doesNothingUntilConfigured() async {
        let model = TipFormListViewModel()
        let tip = record()
        await model.loadFormIfNeeded(for: tip)
        #expect(model.formByRecordId[tip.id] == nil)
    }

    @Test func loadsFormOnceAndKeepsIt() async {
        let provider = CountingFormProvider(result: .success([2: TestData.form(positions: [1, 2, 3])]))
        let model = TipFormListViewModel()
        model.configure(formProvider: provider)
        let tip = record()

        await model.loadFormIfNeeded(for: tip)
        await model.loadFormIfNeeded(for: tip)

        #expect(provider.calls == 1)
        let loaded = model.formByRecordId[tip.id]
        #expect(loaded?.warning == nil)
        #expect(loaded?.fieldScores.count == 1)
        #expect(model.loadingRecordIds.isEmpty)
    }

    @Test func noFormFoundSaysSo() async {
        let model = TipFormListViewModel()
        model.configure(formProvider: CountingFormProvider(result: .success([:])))
        let tip = record()
        await model.loadFormIfNeeded(for: tip)
        #expect(model.formByRecordId[tip.id]?.warning == "No past-performance data found for this race.")
    }

    @Test func aFailedLookupIsShownAndRetriedNextTime() async {
        let provider = CountingFormProvider(result: .failure(NetworkError.invalidResponse))
        let model = TipFormListViewModel()
        model.configure(formProvider: provider)
        let tip = record()

        await model.loadFormIfNeeded(for: tip)
        #expect(model.formByRecordId[tip.id]?.warning == NetworkError.invalidResponse.localizedDescription)

        await model.loadFormIfNeeded(for: tip)
        #expect(provider.calls == 2)
    }
}

/// Returns a fixed result and counts calls.
private final class CountingFormProvider: FormDataProviding, @unchecked Sendable {
    private let lock = NSLock()
    private let result: Result<[Int: FormRecord], Error>
    private var count = 0

    init(result: Result<[Int: FormRecord], Error>) {
        self.result = result
    }

    var calls: Int { lock.withLock { count } }

    func formRecords(for race: Race) async throws -> [Int: FormRecord] {
        lock.withLock { count += 1 }
        return try result.get()
    }
}
