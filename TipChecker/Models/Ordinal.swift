// Ordinal.swift
// TipChecker · Models
//
// One shared "1st / 2nd / 3rd / 21st" formatter for finishing positions.

import Foundation

/// English ordinal text for positions. The single source for every screen,
/// replacing four copies that disagreed (two printed "21th").
enum Ordinal {
    /// - Parameter number: A position, 1 or more.
    /// - Returns: e.g. "1st", "12th", "22nd", "103rd".
    static func string(_ number: Int) -> String {
        let suffix: String
        switch (number % 100, number % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(number)\(suffix)"
    }

    /// - Parameter position: A position, or nil when unknown.
    /// - Returns: The ordinal, or "—" when the position is unknown.
    static func string(orDash position: Int?) -> String {
        position.map(string) ?? "—"
    }
}
