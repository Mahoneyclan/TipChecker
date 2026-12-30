// RacingCountry.swift
// TipChecker · Models
//
// The countries whose racing the app can show, and what each one supports.

import Foundation

/// A country chosen in Settings › Countries.
///
/// Why only Australia has form, a days-ahead card and race history:
/// PuntersEdge builds those from Racing Australia, which covers Australian
/// thoroughbreds only (its OpenAPI spec, read 2026-11-08).
enum RacingCountry: String, CaseIterable, Identifiable, Codable, Sendable {
    // Important: raw values are stored identifiers (saved in settings and
    // sent to PuntersEdge) — never rename.
    case australia = "AU"
    case newZealand = "NZ"
    case greatBritain = "GB"
    case ireland = "IE"
    case unitedStates = "US"
    case canada = "CA"

    /// The ISO code, as PuntersEdge's `country` parameter takes it.
    var id: String { rawValue }

    /// The name shown in Settings and as a heading on the Races tab.
    var displayName: String {
        switch self {
        case .australia: "Australia"
        case .newZealand: "New Zealand"
        case .greatBritain: "Great Britain"
        case .ireland: "Ireland"
        case .unitedStates: "United States"
        case .canada: "Canada"
        }
    }

    /// True for Australia only: form, the days-ahead card and race history.
    var hasFullData: Bool { self == .australia }

    /// The country for a feed's country code. Why nil counts as Australia:
    /// PuntersEdge leaves `country` empty until a meeting is confirmed, and
    /// those races are almost all Australian.
    ///
    /// - Parameter code: The feed's country code, if any.
    /// - Returns: The matching country, or nil for one the app doesn't offer.
    static func from(code: String?) -> RacingCountry? {
        guard let code, !code.isEmpty else { return .australia }
        return RacingCountry(rawValue: code.uppercased())
    }

    /// The `country` query value for a set of countries, e.g. "AU,GB".
    ///
    /// - Parameter countries: The countries to ask for.
    /// - Returns: Their codes in a fixed order, comma-separated.
    static func queryValue(for countries: Set<RacingCountry>) -> String {
        allCases.filter(countries.contains).map(\.rawValue).joined(separator: ",")
    }
}
