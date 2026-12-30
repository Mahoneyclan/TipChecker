// HistoryList.swift
// TipChecker · Views/History
//
// The History tab's rules, kept out of the view so they can be tested: each
// tip's outcome, the filter buttons, grouping by day and the row wording.

import Foundation

/// How a logged tip stands.
enum TipOutcome: Equatable {
    /// The race hasn't started.
    case upcoming
    /// The race has started but no result is recorded yet.
    case needsResult
    case won
    case placed
    /// Didn't win, and didn't place (or no place result for a small field).
    case lost
    /// The tip didn't run: not counted as a loss.
    case scratched

    /// The tip's outcome at `now`.
    init(_ record: TipRecord, now: Date) {
        if record.isSettled {
            if record.tipScratched {
                self = .scratched
            } else if record.friendTipWon == true {
                self = .won
            } else if record.friendTipPlaced == true {
                self = .placed
            } else {
                self = .lost
            }
        } else {
            self = record.raceDate > now ? .upcoming : .needsResult
        }
    }
}

/// The filter buttons above the list.
enum HistoryFilter: CaseIterable, Identifiable {
    case all, needsResult, upcoming

    var id: Self { self }

    /// "All", "Needs a result" or "Upcoming".
    var title: String {
        switch self {
        case .all: "All"
        case .needsResult: "Needs a result"
        case .upcoming: "Upcoming"
        }
    }

    /// True when `outcome` belongs under this filter.
    func includes(_ outcome: TipOutcome) -> Bool {
        switch self {
        case .all: true
        case .needsResult: outcome == .needsResult
        case .upcoming: outcome == .upcoming
        }
    }
}

/// Grouping and wording for the History list.
enum HistoryList {
    /// One day's tips under a heading.
    struct DayGroup: Identifiable {
        /// Start of the Sydney day.
        let day: Date
        /// "Today · Sun 8 Nov" or "Sat 7 Nov".
        let title: String
        /// That day's tips, earliest race first.
        let records: [TipRecord]

        var id: Date { day }
    }

    private static let dayLabel = AUCalendar.dayFormatter("EEE d MMM")

    /// The tips under `filter`, grouped by Sydney day: newest day first, and
    /// within a day in race order, the way a race book reads.
    static func groups(_ records: [TipRecord], filter: HistoryFilter, now: Date) -> [DayGroup] {
        let shown = records.filter { filter.includes(TipOutcome($0, now: now)) }
        let byDay = Dictionary(grouping: shown) { AUCalendar.startOfDay(for: $0.raceDate) }
        return byDay.keys.sorted(by: >).map { day in
            DayGroup(day: day, title: dayTitle(day, now: now),
                     records: (byDay[day] ?? []).sorted { $0.raceDate < $1.raceDate })
        }
    }

    /// How many tips fall under `filter`.
    static func count(_ records: [TipRecord], filter: HistoryFilter, now: Date) -> Int {
        records.count(where: { filter.includes(TipOutcome($0, now: now)) })
    }

    /// "Today · Sun 8 Nov", "Tomorrow · Mon 9 Nov" or "Sat 7 Nov".
    static func dayTitle(_ day: Date, now: Date) -> String {
        let label = dayLabel.string(from: day)
        let today = AUCalendar.startOfDay(for: now)
        if AUCalendar.isSameDay(day, today) { return "Today · \(label)" }
        if let tomorrow = AUCalendar.calendar.date(byAdding: .day, value: 1, to: today),
           AUCalendar.isSameDay(day, tomorrow) {
            return "Tomorrow · \(label)"
        }
        return label
    }

    /// The row's second line, e.g. "Sandown R3 · 2:10 pm · $2.40, market 1st"
    /// for a race to come, "Rosehill R4 · $5.50, market 3rd · ran 2nd" once
    /// run, or "Alice Springs R2 · no result found" while it needs one.
    static func detailLine(_ record: TipRecord, now: Date) -> String {
        let race = record.raceNumber.map { "\(record.track) R\($0)" } ?? "\(record.track) · \(record.raceName)"
        var parts = [race]
        let outcome = TipOutcome(record, now: now)
        if outcome == .upcoming {
            parts.append(record.raceDate.formatted(date: .omitted, time: .shortened))
        }
        if outcome == .needsResult {
            parts.append("no result found")
            return parts.joined(separator: " · ")
        }
        if let price = priceAndRank(record) { parts.append(price) }
        switch outcome {
        case .placed, .lost:
            if let position = record.finishingPosition { parts.append("ran \(Ordinal.string(position))") }
        case .scratched:
            parts.append("scratched")
        default:
            break
        }
        return parts.joined(separator: " · ")
    }

    /// "$2.40, market 1st", "SP $2.40" when the price is the starting price,
    /// or just one half when the other wasn't saved.
    private static func priceAndRank(_ record: TipRecord) -> String? {
        let price = record.tipOddsAtTip.map { String(format: record.marketFromStartingPrice ? "SP $%.2f" : "$%.2f", $0) }
        let rank = record.marketRankAtTip.map { "market \(Ordinal.string($0))" }
        let joined = [price, rank].compactMap { $0 }.joined(separator: ", ")
        return joined.isEmpty ? nil : joined
    }
}
