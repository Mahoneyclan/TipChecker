// RaceDetailViewModelTests.swift
// TipCheckerTests
//
// Tests for RaceDetailViewModel with mock providers and an in-memory store.

import Foundation
import SwiftData
import Testing
@testable import TipChecker

/// Loading, scoring, tip selection and record building on Race Detail.
@MainActor
struct RaceDetailViewModelTests {
    private func loadedViewModel(market: MarketOddsProviding = MockMarketOddsProvider()) async -> RaceDetailViewModel {
        let viewModel = RaceDetailViewModel(race: MockProviders.sampleMeeting.races[0])
        // Keep the container alive for the load: a context whose container is freed traps.
        let container = PersistenceController.makeInMemoryContainer()
        await viewModel.load(
            marketProvider: market,
            formProvider: MockFormDataProvider(),
            fieldProvider: MockRaceCalendarProvider(),
            modelContext: container.mainContext
        )
        return viewModel
    }

    @Test func loadScoresEveryRunnerOnMarketAndForm() async {
        let viewModel = await loadedViewModel()
        #expect(viewModel.marketScores.count == 4)
        #expect(viewModel.formScores.count == 4)
        #expect(viewModel.providerWarnings.isEmpty)
        #expect(viewModel.marketScore(forRunnerNumber: 1)?.marketRank == 1) // $3.40, shortest price
        #expect(!viewModel.isLoading)
    }

    @Test func choosingATipGivesAVerdictWithBothRanks() async {
        let viewModel = await loadedViewModel()
        viewModel.selectFriendTip(runnerNumber: 4)
        #expect(viewModel.verdictLine?.hasPrefix("4th in the market of 4.") == true)
        #expect(viewModel.verdictLine?.contains(" of 4 with form") == true)
    }

    @Test func tipRecordCapturesRanksFavouritesAndField() async throws {
        let viewModel = await loadedViewModel()
        viewModel.selectFriendTip(runnerNumber: 2)
        let record = try #require(viewModel.makeTipRecord())
        #expect(record.friendTipRunnerName == "Better Value")
        #expect(record.marketRankAtTip == 2)
        #expect(record.marketFavouriteRunnerNumber == 1)
        #expect(record.fieldSizeAtJump == 4)
        #expect(record.fieldRunnerNamesByNumber.count == 4)
        #expect(!record.isSettled)
    }

    @Test func syncingTwiceUpdatesTheSameRecordInsteadOfAddingAnother() async throws {
        let viewModel = await loadedViewModel()
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext

        viewModel.selectFriendTip(runnerNumber: 2)
        viewModel.syncRecord(existing: nil, in: context)
        let saved = try #require(try context.fetch(FetchDescriptor<TipRecord>()).first)

        viewModel.selectFriendTip(runnerNumber: 3)
        viewModel.syncRecord(existing: saved, in: context)

        let records = try context.fetch(FetchDescriptor<TipRecord>())
        #expect(records.count == 1)
        #expect(records.first?.friendTipRunnerName == "Market Mover")
    }

    @Test func removingATipClearsItAndDeletesItsRecord() async throws {
        let viewModel = await loadedViewModel()
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        viewModel.selectFriendTip(runnerNumber: 2)
        viewModel.syncRecord(existing: nil, in: context)
        let saved = try #require(try context.fetch(FetchDescriptor<TipRecord>()).first)

        viewModel.removeTip(existing: saved, in: context)

        #expect(viewModel.friendTipRunnerNumber == nil)
        #expect(try context.fetch(FetchDescriptor<TipRecord>()).isEmpty)
        #expect(viewModel.makeTipRecord() == nil) // nothing to log again
    }

    @Test func noTipMeansNothingIsSaved() async throws {
        let viewModel = await loadedViewModel()
        let container = PersistenceController.makeInMemoryContainer()
        viewModel.syncRecord(existing: nil, in: container.mainContext)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TipRecord>()) == 0)
    }

    @Test func aFailingProviderBecomesAWarningWithDetails() async throws {
        let viewModel = await loadedViewModel(market: FailingOddsProvider())
        let warning = try #require(viewModel.providerWarnings.first { $0.message.hasPrefix("Odds:") })
        #expect(warning.details == "HTTP 500: upstream exploded")
        #expect(!warning.message.contains("exploded"))
        #expect(viewModel.marketScores.isEmpty)
        #expect(viewModel.formScores.count == 4) // form still loads
    }
}

/// Odds provider that always fails with a server error.
private struct FailingOddsProvider: MarketOddsProviding {
    func marketPrices(for race: Race) async throws -> [Int: MarketPrice] {
        throw NetworkError.httpStatus(500, body: "upstream exploded")
    }
}
