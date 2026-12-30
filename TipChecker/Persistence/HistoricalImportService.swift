// HistoricalImportService.swift
// TipChecker · Persistence
//
// Imports past settled races from PuntersEdge into HistoricalRaceResult
// rows, which feed the reference-class base rates.

import Foundation
import SwiftData

/// Builds the historical reference-class dataset by auto-importing settled
/// results from PuntersEdge — see `importFromCalendar`'s doc comment.
///
/// Classification always goes through `RaceClassifier` (via
/// `HistoricalRaceResult.init`), the same function the live pipeline
/// uses, so imported base rates and live buckets can never drift apart.
enum HistoricalImportService {
    /// Dedupe key for one imported race — there's no natural unique id
    /// in the source data, so (date, track, name) stands in for one.
    private static func dedupeKey(date: Date, track: String, raceName: String) -> String {
        "\(date.timeIntervalSince1970)|\(track.lowercased())|\(raceName.lowercased())"
    }

    /// Outcome of one import run, shown in Settings.
    struct AutoImportSummary {
        /// Past days the provider returned (successfully, even if empty).
        let daysScanned: Int
        /// Past days the provider couldn't return; retried on the next run.
        let daysFailed: Int
        /// New races saved.
        let racesImported: Int
        /// Races skipped as duplicates, with an unknown distance, or with no
        /// winner or no market rank for the winner.
        let racesSkipped: Int
        /// The first day's fetch error, if any day failed.
        let firstError: Error?
        /// The save error, if the imported races couldn't be saved.
        let saveError: Error?

        /// The plain-language result line shown under the Auto-Import button.
        /// Why it names failures: without it, a run where every day failed
        /// (offline, out of credits) read as a successful "imported 0 races".
        var message: String {
            if let saveError {
                return "Couldn't save the imported races. Try again. (\(saveError.localizedDescription))"
            }
            var text = "Scanned \(daysScanned) days: imported \(racesImported) races (\(racesSkipped) skipped)."
            if daysFailed > 0 {
                let reason = firstError?.localizedDescription ?? "Unknown error."
                text += " \(daysFailed) \(daysFailed == 1 ? "day" : "days") couldn't be fetched and will be retried next time: \(reason)"
            }
            return text
        }
    }

    /// Builds the historical base-rate dataset automatically from
    /// PuntersEdge's own settled results, instead of requiring a
    /// manually-authored JSON file — a personal user has no realistic
    /// way to source and format years of AU racing data by hand.
    /// PuntersEdge's coverage only reaches back a few weeks (see
    /// `PuntersEdgeClient.formRecords(for:)` and its private
    /// `settledRaces(onDay:)`), so this can't deliver "5+
    /// years" of history regardless of settings, and every "Auto-Import
    /// Recent Results" run adds whatever's newly settled since the last one,
    /// so the dataset keeps growing over time.
    ///
    /// Each race's `winningMarketRank` is computed the same way a live
    /// race's market rank is — `MarketScoreEngine`, fed the settled
    /// race's recorded-starting-price `market` values — so it is the
    /// market rank of whichever runner actually won.
    /// The track whitelist (see `AppPreferences.trackWhitelist`)
    /// trades sample size for quality — a thin country meeting's market
    /// isn't a base rate worth trusting the way a deep metro one is.
    ///
    /// Days are counted back from today in Sydney time (`AUCalendar`). A day
    /// the provider can't return is skipped silently, and save errors are
    /// ignored.
    ///
    /// - Parameters:
    ///   - provider: Calendar provider; past days return settled races.
    ///     Each uncached day costs PuntersEdge credits.
    ///   - daysBack: How many days before today to scan (at least 1).
    ///   - trackWhitelist: Venues to include (case-insensitive); nil means all.
    ///   - context: Where new rows are inserted and saved.
    ///   - now: The current time; injectable for tests.
    ///   - onProgress: Called before each day with (day number, total days).
    /// - Returns: Counts of days scanned or failed and races imported or
    ///   skipped, plus any fetch or save error.
    @MainActor
    static func importFromCalendar(
        provider: RaceCalendarProviding,
        daysBack: Int,
        trackWhitelist: Set<String>? = nil,
        into context: ModelContext,
        now: Date = .now,
        onProgress: (@MainActor (Int, Int) -> Void)? = nil
    ) async -> AutoImportSummary {
        // Sydney days, like the rest of the app (see `AUCalendar`): the
        // device's own calendar can be a day out from the racing day.
        let calendar = AUCalendar.calendar
        let today = AUCalendar.sydneyNoon(for: now)
        let totalDays = max(daysBack, 1)
        let normalizedWhitelist = trackWhitelist.map { Set($0.map { $0.lowercased() }) }

        // Only rows from the scanned days can be duplicates, so only those
        // are fetched (a day's races all start after its midnight).
        let earliestDay = calendar.date(byAdding: .day, value: -totalDays, to: today).map(AUCalendar.startOfDay(for:)) ?? .distantPast
        let inWindow = FetchDescriptor<HistoricalRaceResult>(predicate: #Predicate { $0.raceDate >= earliestDay })
        let existing = (try? context.fetch(inWindow)) ?? []
        var seenKeys = Set(existing.map { dedupeKey(date: $0.raceDate, track: $0.track, raceName: $0.raceName) })

        var imported = 0
        var skipped = 0
        var daysScanned = 0
        var daysFailed = 0
        var firstError: Error?

        for offset in 1...totalDays {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            onProgress?(offset, totalDays)

            let meetings: [Meeting]
            do {
                meetings = try await provider.meetings(on: day)
                daysScanned += 1
            } catch {
                daysFailed += 1
                firstError = firstError ?? error
                continue
            }
            // Race history is Australian only: favourite win rates from
            // other countries' racing would skew the reference classes.
            for meeting in meetings where RacingCountry.from(code: meeting.country) == .australia {
                if let normalizedWhitelist, !normalizedWhitelist.contains(meeting.track.lowercased()) {
                    continue
                }
                for race in meeting.races where race.isSettled {
                    let key = dedupeKey(date: race.startTime, track: race.track, raceName: race.name)
                    guard !seenKeys.contains(key) else {
                        skipped += 1
                        continue
                    }
                    // An unknown distance (0) would land in the sprint
                    // bucket and skew its base rates.
                    guard race.distanceMetres > 0,
                          let winner = race.runners.first(where: { $0.finishingPosition == 1 }) else {
                        skipped += 1
                        continue
                    }
                    // The race's market order from recorded starting prices.
                    let marketScores = MarketScoreEngine.score(runners: race.runners)
                    guard let winnerScore = marketScores.first(where: { $0.runnerId == winner.id }) else {
                        skipped += 1
                        continue
                    }

                    let record = HistoricalRaceResult(
                        raceDate: race.startTime,
                        track: race.track,
                        raceName: race.name,
                        raceType: race.raceType,
                        grade: race.grade,
                        distanceMetres: race.distanceMetres,
                        fieldSize: race.fieldSize,
                        winningMarketRank: winnerScore.marketRank,
                        sourceNote: "Auto-imported from PuntersEdge settled results"
                    )
                    context.insert(record)
                    seenKeys.insert(key)
                    imported += 1
                }
            }
        }

        var saveError: Error?
        do {
            try context.save()
        } catch {
            context.rollback()
            saveError = error
        }
        return AutoImportSummary(
            daysScanned: daysScanned, daysFailed: daysFailed, racesImported: imported,
            racesSkipped: skipped, firstError: firstError, saveError: saveError
        )
    }
}
