// RaceListFilter.swift
// TipChecker · Views/RaceSelector
//
// Which meetings the Races tab shows, grouped by country.

import Foundation

/// Picks and groups the meetings to show.
///
/// Why the track choices apply to Australia only: Settings › Tracks lists
/// Australian courses, and there's no "major tracks" list for the other
/// countries yet, so their meetings are all shown.
enum RaceListFilter {
    /// One country's meetings, for a section of the Races tab.
    struct CountryGroup: Identifiable, Equatable {
        /// The country.
        let country: RacingCountry
        /// Its meetings, in the order given.
        let meetings: [Meeting]
        /// The country code.
        var id: String { country.rawValue }
    }

    /// The meetings to show, grouped by country in Settings order.
    ///
    /// - Parameters:
    ///   - meetings: Every meeting fetched for the day.
    ///   - countries: The countries chosen in Settings.
    ///   - trackWhitelist: The Australian tracks chosen in Settings.
    ///   - showAllTracks: True when Settings › Tracks' "All" switch is on:
    ///     every Australian course is shown.
    /// - Returns: Non-empty groups only.
    static func groups(
        _ meetings: [Meeting],
        countries: Set<RacingCountry>,
        trackWhitelist: Set<String>,
        showAllTracks: Bool = false
    ) -> [CountryGroup] {
        RacingCountry.allCases.filter(countries.contains).compactMap { country in
            let shown = meetings.filter { meeting in
                guard RacingCountry.from(code: meeting.country) == country else { return false }
                guard country == .australia, !showAllTracks else { return true }
                return trackWhitelist.contains { VenueName.same($0, meeting.track) }
            }
            return shown.isEmpty ? nil : CountryGroup(country: country, meetings: shown)
        }
    }

    /// The owner's Australian tracks with no meeting on the day, in Settings
    /// order. Why: without it, a short list looks like missing data (the
    /// 2026-11-07 report: 9 tracks chosen, 2 racing).
    ///
    /// - Parameters:
    ///   - meetings: Every meeting fetched for the day.
    ///   - trackWhitelist: The Australian tracks chosen in Settings.
    /// - Returns: The chosen tracks not racing.
    static func notRacing(_ meetings: [Meeting], trackWhitelist: Set<String>) -> [String] {
        let australian = meetings.filter { RacingCountry.from(code: $0.country) == .australia }
        return AppPreferences.selectableTracks.filter { track in
            trackWhitelist.contains(track) && !australian.contains { VenueName.same(track, $0.track) }
        }
    }

    /// Australian courses racing on the day that the track choices hide.
    ///
    /// - Parameters:
    ///   - meetings: Every meeting fetched for the day.
    ///   - trackWhitelist: The Australian tracks chosen in Settings.
    /// - Returns: Their names, sorted.
    static func alsoRacing(_ meetings: [Meeting], trackWhitelist: Set<String>) -> [String] {
        meetings
            .filter { RacingCountry.from(code: $0.country) == .australia }
            .filter { meeting in !trackWhitelist.contains { VenueName.same($0, meeting.track) } }
            .map(\.track)
            .sorted()
    }

    /// The next races to start among the shown meetings, soonest first.
    ///
    /// - Parameters:
    ///   - groups: The meetings shown.
    ///   - now: The current time.
    ///   - limit: How many to return.
    /// - Returns: Up to `limit` races not yet started or run.
    static func nextToStart(in groups: [CountryGroup], now: Date, limit: Int = 2) -> [Race] {
        Array(
            groups.flatMap(\.meetings).flatMap(\.races)
                .filter { $0.startTime > now && !$0.isSettled }
                .sorted { $0.startTime < $1.startTime }
                .prefix(limit)
        )
    }
}
