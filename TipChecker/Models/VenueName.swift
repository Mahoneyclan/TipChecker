// VenueName.swift
// TipChecker · Models
//
// Whether two venue names mean the same racecourse, when feeds spell it
// differently.

import Foundation

/// Venue-name matching across feeds.
///
/// Why: Racing Australia's acceptance card uses official names ("Royal
/// Randwick", "Sportsbet Bundaberg"), while the bookmaker feeds and results
/// use short ones ("Randwick", "Bundaberg"), and there's no shared venue
/// code (checked against live samples, 2026-11-02). Two names match when
/// every word of the shorter is in the longer.
enum VenueName {
    /// The name's words, lowercased, split on anything not a letter or digit.
    ///
    /// - Parameter name: A venue name.
    /// - Returns: Its words, e.g. "Mansfield,Picnic" → ["mansfield", "picnic"].
    static func words(_ name: String) -> [String] {
        name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// How well two names match: nil when they don't, otherwise the number of
    /// words they share, with an exact match (same words) scoring highest.
    /// Why a score: "Sunshine Coast" is inside both "Sunshine Coast" and
    /// "Sunshine Coast Poly Track", so the exact one must win.
    ///
    /// - Parameters:
    ///   - lhs: One venue name.
    ///   - rhs: The other.
    /// - Returns: The score, or nil when they aren't the same venue.
    static func matchScore(_ lhs: String, _ rhs: String) -> Int? {
        let left = Set(words(lhs)), right = Set(words(rhs))
        guard !left.isEmpty, !right.isEmpty else { return nil }
        if left == right { return Int.max }
        let (shorter, longer) = left.count <= right.count ? (left, right) : (right, left)
        return shorter.isSubset(of: longer) ? shorter.count : nil
    }

    /// Whether two names are the same venue (see `matchScore(_:_:)`).
    ///
    /// - Parameters:
    ///   - lhs: One venue name.
    ///   - rhs: The other.
    /// - Returns: True when one name's words are all in the other.
    static func same(_ lhs: String, _ rhs: String) -> Bool {
        matchScore(lhs, rhs) != nil
    }

    /// The candidate at the same venue with the best match, for picking a
    /// race across feeds.
    ///
    /// - Parameters:
    ///   - venue: The venue to look for.
    ///   - candidates: Items to choose from.
    ///   - name: Each item's venue name.
    /// - Returns: The best-matching item, or nil when none is at that venue.
    static func best<T>(for venue: String, in candidates: [T], name: (T) -> String) -> T? {
        candidates
            .compactMap { candidate in matchScore(venue, name(candidate)).map { (candidate, $0) } }
            .max { $0.1 < $1.1 }?
            .0
    }
}
