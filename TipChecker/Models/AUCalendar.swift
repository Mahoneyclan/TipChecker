// AUCalendar.swift
// TipChecker · Models
//
// The Sydney-time calendar shared by networking and UI so both agree
// on which racing day a moment belongs to.

import Foundation

/// Single source of truth for "what day is it in Australian racing
/// terms" — used by both the PuntersEdge client (to route live vs
/// settled requests) and the UI (date picker, past/future labeling) so
/// the two can never disagree about which day a given moment falls on.
/// Why: with the device's own `Calendar.current`, a phone in another
/// timezone (or Sydney during its October DST-gap hour) could pick a
/// date in the UI that the network layer read as a *different* Sydney
/// day.
enum AUCalendar {
    /// `Australia/Sydney`. Force-unwrap is safe: a compile-time constant, valid IANA identifier.
    static let timeZone = TimeZone(identifier: "Australia/Sydney")!

    /// A fresh Gregorian calendar in Sydney time (a new value each call, so callers can't mutate a shared one).
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Midnight at the start of the Sydney day containing `date`.
    ///
    /// - Parameter date: Any instant.
    /// - Returns: The start of that Sydney calendar day.
    static func startOfDay(for date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// Whether two instants fall on the same Sydney calendar day.
    ///
    /// - Parameters:
    ///   - lhs: First instant.
    ///   - rhs: Second instant.
    /// - Returns: `true` when both share a Sydney start-of-day.
    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        startOfDay(for: lhs) == startOfDay(for: rhs)
    }

    /// Snaps to noon on the Sydney day the given date represents — a
    /// stable anchor immune both to the device's own timezone (a date
    /// picked from a UI control this way always maps to the Sydney day
    /// the user actually tapped) and to Sydney's own spring-forward gap
    /// (02:00–03:00 each October), which noon is nowhere near.
    ///
    /// - Parameter date: Any instant on the wanted Sydney day.
    /// - Returns: 12:00 Sydney time that day.
    static func sydneyNoon(for date: Date) -> Date {
        let day = startOfDay(for: date)
        return calendar.date(byAdding: .hour, value: 12, to: day) ?? day
    }

    /// A fixed-format `DateFormatter` anchored to this calendar and
    /// `en_US_POSIX` — without an explicit locale, `yyyy-MM-dd` inherits
    /// `Locale.current` and can silently emit the wrong calendar's year
    /// (e.g. a Buddhist-calendar or Japanese-era region) or non-Latin
    /// digits, which would corrupt both the `/results?date=` query
    /// parameter and the disk-cache filename it's also used as.
    ///
    /// - Parameter format: A fixed `DateFormatter` pattern, e.g. `"yyyy-MM-dd"`.
    /// - Returns: A new formatter; create once and keep it, as formatters are costly.
    static func dayFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.timeZone = timeZone
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }
}
