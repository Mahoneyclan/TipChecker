// TipRecordSettlementService.swift
// TipChecker · Persistence
//
// Fills in results for logged tips whose races have already been run,
// when the History tab opens.

import Foundation
import SwiftData

/// Fills in results for every unsettled `TipRecord` whose race has
/// clearly been run, the same way reopening the race would. Why: without
/// it, a tip only gets a result if it is typed in (`SettleResultView`) or
/// its race is reopened, and a forgotten tip is left out of the
/// Scoreboard.
@MainActor
enum TipRecordSettlementService {
    /// Counts from one settlement pass, shown on the History tab.
    struct Summary {
        /// Unsettled tips looked up (one per tip, not per distinct race).
        var tipsChecked = 0
        /// Records that gained a result in this pass.
        var recordsSettled = 0
        /// Set when the results couldn't be saved; they were rolled back
        /// and are tried again on the next pass.
        var saveError: Error?
    }

    /// Matches with `TipRecord.isLogged(for:)` rather than by `raceId`, since
    /// a tip logged from the live feed or the acceptance card carries a
    /// different (or made-up) id from `/results`, and the card's venue names
    /// differ too. In practice a settled race matches by the tipped horse
    /// being in its field on that day.
    ///
    /// Only tips from days before today (Sydney time) are checked. A day the
    /// provider can't return is skipped and retried on the next call.
    ///
    /// - Parameters:
    ///   - provider: Calendar provider; past days return settled races (cached
    ///     on disk after the first fetch, so repeat calls are free).
    ///   - context: Context holding the `TipRecord`s; saved only if something
    ///     settled, and rolled back if that save fails (see `Summary.saveError`).
    /// - Returns: How many records were checked and settled.
    static func settleOutstanding(
        provider: RaceCalendarProviding,
        into context: ModelContext
    ) async -> Summary {
        var summary = Summary()
        // Only days that have clearly finished — "today" can still be
        // mid-card, and RaceSelectorView's live+settled merge already
        // handles same-day browsing separately from this cache-backed
        // past-day path. The date is filtered in the store; "unsettled"
        // in code, because `actualPlacings` is an encoded array.
        let today = AUCalendar.startOfDay(for: .now)
        let beforeToday = FetchDescriptor<TipRecord>(predicate: #Predicate { $0.raceDate < today })
        let unsettled = ((try? context.fetch(beforeToday)) ?? []).filter { $0.actualPlacings.isEmpty }
        guard !unsettled.isEmpty else { return summary }

        let byDay = Dictionary(grouping: unsettled) {
            AUCalendar.startOfDay(for: $0.raceDate)
        }
        guard !byDay.isEmpty else { return summary }

        for (day, records) in byDay {
            guard let meetings = try? await provider.meetings(on: day) else { continue }
            summary.tipsChecked += records.count
            let settledRaces = meetings.flatMap(\.races).filter(\.isSettled)

            for record in records {
                guard let match = record.bestMatch(in: settledRaces) else { continue }

                record.applyResult(from: match)
                guard record.isSettled else { continue }
                summary.recordsSettled += 1
            }
        }

        if summary.recordsSettled > 0 {
            do {
                try context.save()
            } catch {
                context.rollback()
                summary.saveError = error
                summary.recordsSettled = 0
            }
        }
        return summary
    }
}
