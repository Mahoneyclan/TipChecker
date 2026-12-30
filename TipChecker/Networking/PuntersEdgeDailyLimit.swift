// PuntersEdgeDailyLimit.swift
// TipChecker · Networking
//
// The daily credit limit: counts the PuntersEdge credits spent per Sydney
// day and refuses a request that would pass the user's limit, so browsing
// can't quietly use up the month's credits.

import Foundation

/// How many PuntersEdge credits were spent on one Sydney day.
struct PuntersEdgeDailyUsage: Equatable, Sendable {
    /// The Sydney day, as `yyyy-MM-dd`.
    let day: String
    /// Credits spent that day.
    let count: Int
}

/// PuntersEdge's published prices, in credits per request. Checked on
/// puntersedge.online/api/pricing on 2026-12-26; update them here only.
enum PuntersEdgeCredits {
    /// The free plan's credits, reset on the 1st of each month.
    static let freePlanMonthly = 1_500
    /// One day's results (per page).
    static let results = 2

    /// What one request costs.
    ///
    /// - Parameter path: The request's path, e.g. "/v1/racing/form".
    /// - Returns: The published price; the dearest the app uses for a path not
    ///   listed, so a new one can't be undercounted.
    static func cost(ofPath path: String) -> Int {
        switch path {
        case "/v1/racing/events": 1
        case "/v1/racing/results": results
        case "/v1/racing/acceptances": 2
        default: 3 // best-odds and form
        }
    }
}

/// Rules for the daily limit.
enum PuntersEdgeDailyLimit {
    /// The limit before the user changes it: 50 a day fits the free plan's
    /// 1,500 a month.
    static let defaultLimit = 50
    /// The range offered in Settings. A first look at a day and a few races
    /// takes about 20 credits, so very low limits aren't offered; the ceiling
    /// still stops a runaway.
    static let allowedRange = 50...500
    /// The Settings stepper's step.
    static let step = 25

    /// The Sydney day `date` falls on, as `yyyy-MM-dd`, so the count
    /// resets at Sydney midnight wherever the phone is.
    ///
    /// - Parameter date: Any instant.
    /// - Returns: The day key.
    static func dayKey(for date: Date) -> String {
        let parts = AUCalendar.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Credits already spent today; a count saved on an earlier day is 0.
    ///
    /// - Parameters:
    ///   - usage: The saved usage, or nil if none.
    ///   - now: The current time.
    /// - Returns: Today's count.
    static func usedToday(_ usage: PuntersEdgeDailyUsage?, now: Date) -> Int {
        guard let usage, usage.day == dayKey(for: now) else { return 0 }
        return usage.count
    }

    /// Keeps a saved limit within `allowedRange`, in case the stored value
    /// was changed outside the app.
    ///
    /// - Parameter limit: The saved limit.
    /// - Returns: The limit to enforce.
    static func clamped(_ limit: Int) -> Int {
        min(max(limit, allowedRange.lowerBound), allowedRange.upperBound)
    }
}

/// Where the limit and today's count are read and saved. Injected into
/// `PuntersEdgeClient` so tests count in memory, not in the app's settings.
struct PuntersEdgeUsageMeter: Sendable {
    /// The user's limit.
    let limit: @Sendable () -> Int
    /// The saved usage, or nil if none.
    let load: @Sendable () -> PuntersEdgeDailyUsage?
    /// Saves the usage.
    let save: @Sendable (PuntersEdgeDailyUsage) -> Void

    /// The app's meter, kept in `AppPreferences`.
    static let saved = PuntersEdgeUsageMeter(
        limit: { AppPreferences.puntersEdgeDailyLimit },
        load: { AppPreferences.puntersEdgeUsage },
        save: { AppPreferences.puntersEdgeUsage = $0 }
    )

    /// Counts one request's credits, or refuses it when they'd pass today's limit.
    /// Called before the request is sent, so a request that then fails is
    /// still counted: PuntersEdge may have charged for it.
    ///
    /// - Parameters:
    ///   - credits: What the request costs (`PuntersEdgeCredits.cost(ofPath:)`).
    ///   - now: The current time.
    /// - Throws: `NetworkError.dailyLimitReached` when the limit would be
    ///   passed (nothing is counted).
    func spend(_ credits: Int, now: Date) throws {
        let limit = PuntersEdgeDailyLimit.clamped(limit())
        let used = PuntersEdgeDailyLimit.usedToday(load(), now: now)
        guard used + credits <= limit else { throw NetworkError.dailyLimitReached(limit: limit) }
        save(PuntersEdgeDailyUsage(day: PuntersEdgeDailyLimit.dayKey(for: now), count: used + credits))
    }
}
