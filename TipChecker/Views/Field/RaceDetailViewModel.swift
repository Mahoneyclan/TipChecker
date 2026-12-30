// RaceDetailViewModel.swift
// TipChecker · Views/Field
//
// State and logic for Race Detail: fills in the field, odds and form,
// scores runners, and builds the tip record and verdict text.

import Foundation
import Observation
import SwiftData

/// Loads and scores one race and holds the user's tip.
/// Main-actor isolated: all state is UI state. One instance per visit.
@MainActor
@Observable
final class RaceDetailViewModel {
    /// The race, updated in place as the field, prices and form arrive.
    private(set) var race: Race
    /// Market ranks for priced runners.
    private(set) var marketScores: [MarketScore] = []
    /// Form ranks for runners with form.
    private(set) var formScores: [FormScore] = []
    /// Historical base rate for this race's bucket, if any races were imported.
    private(set) var baseRate: BucketBaseRate?
    /// True while `load` runs.
    private(set) var isLoading = false
    /// One plain-language warning, plus optional technical detail shown behind
    /// "Details".
    struct ProviderWarning: Hashable {
        /// Plain message, prefixed with the provider or section, e.g. "Betfair: …".
        let message: String
        /// Raw detail for diagnosis; nil when there's nothing extra.
        let details: String?
    }

    /// One entry per provider that failed or returned nothing, shown at the
    /// top of Race Detail. Also holds a failed History save (set from
    /// `RaceDetailViewModel+History.swift`, hence the internal setter).
    var providerWarnings: [ProviderWarning] = []

    /// The runner the friend tipped; nil until the user picks one.
    var friendTipRunnerNumber: Int?

    /// - Parameter race: The race as listed on the Races tab (live races have only scratchings).
    init(race: Race) {
        self.race = race
    }

    /// Field, odds and base-rate context, then Form once the field is
    /// confirmed final (see `loadForm()`). Every source is PuntersEdge.
    ///
    /// Settled races skip the field and odds calls: their runners already
    /// carry final positions and starting prices. Provider failures become
    /// `providerWarnings` rather than errors.
    ///
    /// - Parameters:
    ///   - marketProvider: Odds source.
    ///   - formProvider: Form source.
    ///   - fieldProvider: Full-field source, used when the race arrives with
    ///     scratchings only.
    ///   - modelContext: Used to read imported historical results.
    func load(
        marketProvider: MarketOddsProviding,
        formProvider: FormDataProviding,
        fieldProvider: RaceFieldProviding,
        modelContext: ModelContext
    ) async {
        isLoading = true
        providerWarnings = []
        defer { isLoading = false }

        if !race.isSettled {
            await seedFieldIfNeeded(from: fieldProvider)
            let prices = await safeCall(label: "Odds") { try await marketProvider.marketPrices(for: self.race) }
            // An empty answer is normal well before the race: bookmakers
            // open their markets from about the evening before.
            if prices?.isEmpty == true {
                providerWarnings.append(ProviderWarning(message: "Odds: bookmakers haven't opened this race yet. Odds usually appear the day before.", details: nil))
            }
            var updatedRunners = race.runners
            for index in updatedRunners.indices {
                updatedRunners[index].market = prices?[updatedRunners[index].number]
            }
            race.runners = updatedRunners
        }

        // No base rate for an unknown distance (its bucket would be a
        // guess) or an overseas race (race history is Australian only).
        if race.knownDistanceBucket == nil || !race.isAustralian {
            baseRate = nil
        } else {
            // Only this race's bucket is needed, so only its rows are fetched.
            let bucket = race.bucketKey.stableIdentifier
            let descriptor = FetchDescriptor<HistoricalRaceResult>(predicate: #Predicate { $0.bucketIdentifier == bucket })
            let historicalResults = (try? modelContext.fetch(descriptor)) ?? []
            baseRate = BaseRateStore.computeBaseRates(from: historicalResults)[bucket]
        }

        marketScores = MarketScoreEngine.score(runners: race.runners)

        // The field is confirmed final at this point — either the race
        // was already settled, or the live-field seeding above has run
        // (with a provider warning appended if it couldn't find one).
        // Fetching Form here, rather than earlier, avoids snapshotting
        // an all-scratched-placeholder field, which would match nothing
        // and never retry.
        await loadForm(using: formProvider)
    }

    /// A race listed with scratchings only (today's calendar) gets its full
    /// field here, keeping the scratchings already in hand.
    private func seedFieldIfNeeded(from fieldProvider: RaceFieldProviding) async {
        guard race.runners.allSatisfy(\.scratched) else { return }
        let scratchedNumbers = Set(race.runners.filter(\.scratched).map(\.number))
        let fetched = await safeCall(label: "Field") { try await fieldProvider.fieldRunners(for: self.race) } ?? []
        let active = fetched.filter { !scratchedNumbers.contains($0.number) }
        if active.isEmpty {
            providerWarnings.append(ProviderWarning(message: "Field: this race's runners aren't published yet. Try again closer to race day.", details: nil))
        } else {
            race.runners = race.runners.filter(\.scratched) + active
        }
    }

    /// Shown instead of form on an overseas race.
    static let formIsAustralianOnly = "Form isn't available for races outside Australia, so only the Market rank is shown."

    private func loadForm(using formProvider: FormDataProviding) async {
        // PuntersEdge's form comes from Racing Australia: asking for an
        // overseas race would spend 3 credits on an empty answer.
        guard race.isAustralian else {
            providerWarnings.append(ProviderWarning(message: Self.formIsAustralianOnly, details: nil))
            formScores = []
            return
        }
        let form = await safeCall(label: "Form") { try await formProvider.formRecords(for: self.race) }
        // A failed lookup already added its own warning via `safeCall`.
        if form?.isEmpty == true {
            let suffix = race.isSettled ? "." : " yet."
            providerWarnings.append(ProviderWarning(message: "Form: no past-performance data available for this race\(suffix)", details: nil))
        }

        var updatedRunners = race.runners
        for index in updatedRunners.indices {
            if let record = form?[updatedRunners[index].number] {
                updatedRunners[index].form = record
            }
        }
        race.runners = updatedRunners
        formScores = FormScoreEngine.score(runners: race.runners, currentDistanceBucket: race.knownDistanceBucket)
    }

    private func safeCall<T>(label: String, _ operation: () async throws -> T) async -> T? {
        do {
            return try await operation()
        } catch {
            providerWarnings.append(ProviderWarning(message: "\(label): \(error.localizedDescription)", details: NetworkError.details(for: error)))
            return nil
        }
    }

    /// - Parameter number: Saddlecloth number.
    /// - Returns: The runner with that number, if any.
    func runner(number: Int) -> Runner? {
        race.runners.first { $0.number == number }
    }

    /// - Parameter number: Saddlecloth number.
    /// - Returns: That runner's market score, if priced.
    func marketScore(forRunnerNumber number: Int) -> MarketScore? {
        guard let runner = runner(number: number) else { return nil }
        return marketScores.first { $0.runnerId == runner.id }
    }

    /// - Parameter number: Saddlecloth number.
    /// - Returns: That runner's form score, if it has form.
    func formScore(forRunnerNumber number: Int) -> FormScore? {
        guard let runner = runner(number: number) else { return nil }
        return formScores.first { $0.runnerId == runner.id }
    }

    /// Restores a previously-logged tip so reopening an already-tipped
    /// race shows it again instead of a blank slate (this view model is
    /// rebuilt on every visit). Does nothing if a tip is already chosen this
    /// visit, so it can't overwrite a fresh choice.
    ///
    /// - Parameter record: The saved tip for this race.
    func restoreFromExistingRecord(_ record: TipRecord) {
        guard friendTipRunnerNumber == nil else { return }
        friendTipRunnerNumber = record.friendTipRunnerNumber
    }

    /// Sets the friend's tip.
    ///
    /// - Parameter runnerNumber: The tipped runner's number.
    func selectFriendTip(runnerNumber: Int) {
        friendTipRunnerNumber = runnerNumber
    }
}
