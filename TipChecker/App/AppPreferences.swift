// AppPreferences.swift
// TipChecker · App
//
// Non-secret user preferences stored in UserDefaults.

import Foundation

/// Simple user preferences — UserDefaults, not Keychain, since none of
/// this is a secret. Separate from `APICredentials` for that reason.
enum AppPreferences {
    /// - Important: Stored identifier — never rename.
    private static let trackWhitelistKey = "autoImport.trackWhitelist"

    /// Tracks worth trusting: deep, efficient markets, unlike a thin
    /// country meeting where a handful of bets can swing the price.
    /// This is what the picker in Settings offers and what the
    /// preference defaults to before the user has ever changed it. Used
    /// both to scope the Races list and to restrict the base-rate
    /// auto-import — one preference, not two, since there's no reason
    /// someone would want a different track set for each.
    static let selectableTracks: [String] = [
        // NSW
        "Rosehill", "Randwick", "Warwick Farm", "Newcastle", "Gosford",
        // VIC
        "Flemington", "Caulfield", "Moonee Valley", "Sandown", "Geelong",
        // QLD
        "Eagle Farm", "Doomben", "Gold Coast", "Sunshine Coast",
        // SA
        "Morphettville",
        // WA
        "Ascot", "Belmont",
    ]

    /// The major metro tracks selected before the user changes anything.
    static let defaultTrackWhitelist: Set<String> = [
        "Rosehill", "Flemington", "Randwick", "Caulfield",
        "Moonee Valley", "Eagle Farm", "Doomben",
    ]

    /// The tracks the user has chosen in Settings, or `defaultTrackWhitelist` if never set.
    static var trackWhitelist: Set<String> {
        get {
            guard let saved = UserDefaults.standard.array(forKey: trackWhitelistKey) as? [String] else {
                return defaultTrackWhitelist
            }
            return Set(saved)
        }
        set {
            UserDefaults.standard.set(Array(newValue), forKey: trackWhitelistKey)
        }
    }

    /// - Important: Stored identifier — never rename.
    private static let showAllTracksKey = "tracks.showAll"

    /// True when Settings › Tracks' "All" switch is on: the Races list shows
    /// every Australian course, not just `trackWhitelist`. The race-history
    /// import still uses `trackWhitelist`, so thin country markets don't skew
    /// the favourite win rates. Off until switched on.
    static var showAllTracks: Bool {
        get { UserDefaults.standard.bool(forKey: showAllTracksKey) }
        set { UserDefaults.standard.set(newValue, forKey: showAllTracksKey) }
    }

    /// - Important: Stored identifier — never rename.
    private static let setupDismissedKey = "setup.dismissed"

    /// True once the first-run setup screen has been closed, with a key or
    /// with "Look around with sample data", so it isn't offered again.
    /// Delete All resets it.
    static var setupDismissed: Bool {
        get { UserDefaults.standard.bool(forKey: setupDismissedKey) }
        set { UserDefaults.standard.set(newValue, forKey: setupDismissedKey) }
    }

    /// Where builds before 2026-11-29 saved the Settings › Countries choice.
    /// No longer read; kept so Delete All My Data still clears it.
    /// - Important: Stored identifier — never rename.
    private static let countriesKey = "racing.countries"

    /// The countries whose racing the app shows: Australia only (owner,
    /// 2026-11-29; docs/DECISIONS.md). A saved choice from an older build is
    /// ignored.
    static let selectedCountries: Set<RacingCountry> = [.australia]

    /// - Important: Stored identifier — never rename.
    private static let creditsRemainingKey = "puntersEdge.lastKnownCreditsRemaining"

    /// Captured from the `X-Credits-Remaining` header PuntersEdge sends
    /// on every response — free to read this way, unlike a dedicated
    /// balance-check call which would itself cost a credit. Persisted, so it
    /// shows the last value seen in any session; `nil` until the first real
    /// API call ever completes.
    static var lastKnownPuntersEdgeCreditsRemaining: Int? {
        get {
            let value = UserDefaults.standard.integer(forKey: creditsRemainingKey)
            return UserDefaults.standard.object(forKey: creditsRemainingKey) == nil ? nil : value
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: creditsRemainingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: creditsRemainingKey)
            }
        }
    }

    /// - Important: Stored identifier — never rename.
    private static let runnerSortOrderKey = "raceDetail.runnerSortOrder"

    /// The last sort order picked on Race Detail; `.number` until one is picked.
    static var runnerSortOrder: RunnerSortOrder {
        get {
            UserDefaults.standard.string(forKey: runnerSortOrderKey).flatMap(RunnerSortOrder.init(rawValue:)) ?? .number
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: runnerSortOrderKey) }
    }

    /// The PuntersEdge plan's reach, saved by builds before 2026-11-02 (the
    /// app no longer needs it). Kept only so `resetAll()` clears it.
    /// - Important: Stored identifier — never rename.
    private static let horizonHoursKey = "puntersEdge.horizonHours"

    /// - Important: Stored identifier — never rename.
    private static let dailyLimitKey = "puntersEdge.dailyLimit"

    /// The most PuntersEdge requests the app sends in one Sydney day, set in
    /// Settings; `PuntersEdgeDailyLimit.defaultLimit` until changed.
    static var puntersEdgeDailyLimit: Int {
        get {
            UserDefaults.standard.object(forKey: dailyLimitKey) == nil
                ? PuntersEdgeDailyLimit.defaultLimit
                : PuntersEdgeDailyLimit.clamped(UserDefaults.standard.integer(forKey: dailyLimitKey))
        }
        set {
            UserDefaults.standard.set(PuntersEdgeDailyLimit.clamped(newValue), forKey: dailyLimitKey)
        }
    }

    /// - Important: Stored identifiers — never rename.
    private static let usageDayKey = "puntersEdge.usageDay"
    private static let usageCountKey = "puntersEdge.usageCount"

    /// PuntersEdge requests counted on the last day any were sent; nil until
    /// the first. Written by `PuntersEdgeUsageMeter.saved`.
    static var puntersEdgeUsage: PuntersEdgeDailyUsage? {
        get {
            guard let day = UserDefaults.standard.string(forKey: usageDayKey) else { return nil }
            return PuntersEdgeDailyUsage(day: day, count: UserDefaults.standard.integer(forKey: usageCountKey))
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.day, forKey: usageDayKey)
                UserDefaults.standard.set(newValue.count, forKey: usageCountKey)
            } else {
                UserDefaults.standard.removeObject(forKey: usageDayKey)
                UserDefaults.standard.removeObject(forKey: usageCountKey)
            }
        }
    }

    // MARK: - Install tracking and reset

    /// Set on the first launch of each install.
    /// - Important: Stored identifier — never rename.
    private static let hasLaunchedKey = "install.hasLaunched"

    /// Written by builds before 2026-10-23 on their first launch (the removed
    /// `SecretsSeeder`). Read only, so an existing install upgrading to this
    /// build isn't mistaken for a fresh one.
    private static let legacySeededKey = "SecretsSeeder.hasSeeded"

    /// Whether this is the first launch of a new install, then records that the
    /// install has launched. UserDefaults are deleted with the app but Keychain
    /// items aren't, so "no UserDefaults trace" means any Keychain items are
    /// leftovers from a previous install.
    ///
    /// - Parameter defaults: The store to check; injectable for tests.
    /// - Returns: `true` only on the first launch of a fresh install.
    /// - Note: Side effect: sets the launched flag, so later calls return `false`.
    static func consumeIsFreshInstall(defaults: UserDefaults = .standard) -> Bool {
        let launchedBefore = [hasLaunchedKey, legacySeededKey, trackWhitelistKey, creditsRemainingKey]
            .contains { defaults.object(forKey: $0) != nil }
        defaults.set(true, forKey: hasLaunchedKey)
        return !launchedBefore
    }

    /// Removes every preference (setup screen shown, countries, tracks and the "All" switch, credits count, plan reach, daily
    /// limit and today's count, runner sort order, legacy flag) for
    /// "Delete all my data". Keeps the launched flag, since this install has
    /// launched.
    ///
    /// - Parameter defaults: The store to reset; injectable for tests.
    static func resetAll(defaults: UserDefaults = .standard) {
        for key in [setupDismissedKey, countriesKey, showAllTracksKey, trackWhitelistKey, creditsRemainingKey, horizonHoursKey, dailyLimitKey, usageDayKey, usageCountKey, runnerSortOrderKey, legacySeededKey] {
            defaults.removeObject(forKey: key)
        }
    }
}
