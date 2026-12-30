// TippedRaceRefresher.swift
// TipChecker · Persistence
//
// Collects odds and form for tipped races that haven't run yet, whenever
// the app opens, so a tip logged early is still measured against the
// market without the user reopening its race.

import Foundation
import SwiftData

/// Tops up tipped races before they run.
///
/// Why: a tip logged days ahead has no odds yet (bookmakers open the evening
/// before), and the Scoreboard needs them. This does what reopening the race
/// would: loads its field, odds and form and syncs the tip, which fills
/// only the gaps (`TipRecord.merge`'s frozen-snapshot rule). Whatever it
/// misses, the starting price fills at settlement.
@MainActor
enum TippedRaceRefresher {
    /// What one pass did.
    struct Summary: Equatable {
        /// Tips that needed odds or form.
        var tipsChecked = 0
        /// Of those, tips whose race was found and loaded.
        var tipsRefreshed = 0
        /// Plain message for the first race that couldn't be loaded; nil when all went well.
        var problem: String?
    }

    /// Shortest gap between passes. Why 15 minutes: each pass can cost a few
    /// credits (today's calendar, one odds pull), and the app comes to the
    /// front far more often than odds need refreshing.
    static let minimumInterval: TimeInterval = 15 * 60

    /// How far back a "not run yet" race may start. Why 3 hours: a race on a
    /// card from days ahead is saved with its local clock read as Sydney
    /// time, up to 3 hours early for Perth (see
    /// `PuntersEdgeMapper.startTime(onDay:localClock:)`). The live race's
    /// exact time decides what may still change.
    static let earlyStartAllowance: TimeInterval = 3 * 3600

    private static var lastRun: Date?

    /// Loads every tipped race that hasn't run yet and is missing its odds or
    /// form, up to `PuntersEdgeClient.maximumDaysAhead` days out.
    ///
    /// - Parameters:
    ///   - environment: The app's providers.
    ///   - context: Where the tips are read and saved.
    ///   - now: The current time.
    ///   - force: Run even if the last pass was under `minimumInterval` ago.
    /// - Returns: What the pass did, or nil when it was skipped as too soon.
    @discardableResult
    static func refreshUpcoming(
        environment: AppEnvironment,
        into context: ModelContext,
        now: Date = .now,
        force: Bool = false
    ) async -> Summary? {
        if !force, let lastRun, now.timeIntervalSince(lastRun) < minimumInterval { return nil }
        lastRun = now

        let from = now.addingTimeInterval(-earlyStartAllowance)
        let until = AUCalendar.calendar.date(byAdding: .day, value: PuntersEdgeClient.maximumDaysAhead + 1, to: AUCalendar.startOfDay(for: now)) ?? now
        let upcoming = FetchDescriptor<TipRecord>(predicate: #Predicate { $0.raceDate > from && $0.raceDate < until })
        let needy = ((try? context.fetch(upcoming)) ?? []).filter {
            !$0.isSettled && ($0.tipMarketProbabilityAtTip == nil || $0.formRankAtTip == nil)
        }
        var summary = Summary(tipsChecked: needy.count)
        guard !needy.isEmpty else { return summary }

        for (day, records) in Dictionary(grouping: needy, by: { AUCalendar.startOfDay(for: $0.raceDate) }) {
            let races: [Race]
            do {
                races = try await environment.calendarProvider.meetings(on: day).flatMap(\.races)
            } catch {
                summary.problem = summary.problem ?? error.localizedDescription
                continue
            }
            for record in records {
                guard let race = record.bestMatch(in: races) else { continue }
                let viewModel = RaceDetailViewModel(race: race)
                viewModel.restoreFromExistingRecord(record)
                await viewModel.load(
                    marketProvider: environment.marketProvider,
                    formProvider: environment.formProvider,
                    fieldProvider: environment.fieldProvider,
                    modelContext: context
                )
                viewModel.syncRecord(existing: record, in: context)
                summary.tipsRefreshed += 1
                if let warning = viewModel.providerWarnings.first(where: { $0.details != nil }) {
                    summary.problem = summary.problem ?? warning.message
                }
            }
        }
        return summary
    }
}
