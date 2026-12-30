// AppEnvironment.swift
// TipChecker · App
//
// Chooses real or mock providers at launch and hands them to every
// screen through the SwiftUI environment.

import Foundation
import Observation

/// Wires up which providers the app talks to: PuntersEdge for everything
/// (races, fields, odds, form and results), or sample data when no
/// PuntersEdge key is saved yet, so the app can be explored first. A
/// provider failure becomes one warning line on Race Detail (via
/// `RaceDetailViewModel`'s `safeCall`) rather than an error for the
/// whole screen.
///
/// Built at launch and rebuilt when a key is saved or deleted
/// (`forCurrentCredentials()`, `EnvironmentValues.reloadProviders`).
@Observable
final class AppEnvironment {
    /// Source of meetings, races and settled results.
    let calendarProvider: RaceCalendarProviding
    /// Source of odds.
    let marketProvider: MarketOddsProviding
    /// Source of runners' past form.
    let formProvider: FormDataProviding
    /// Source of a race's full field, for races listed with scratchings only.
    let fieldProvider: RaceFieldProviding
    /// True when no PuntersEdge key is saved and sample data is shown.
    let isUsingMockData: Bool
    /// Nil when using mock data — there's no real disk cache to clear.
    let resultsCacheClearing: ResultsCacheClearing?
    /// Why the last tipped-race top-up (`TippedRaceRefresher`) couldn't
    /// load a race, shown on the History tab; nil when it went well.
    var upcomingTipsProblem: String?

    /// - Parameter useMocks: `true` for sample data (also used by previews), `false` for live providers.
    init(useMocks: Bool) {
        isUsingMockData = useMocks
        if useMocks {
            let mockCalendar = MockRaceCalendarProvider()
            calendarProvider = mockCalendar
            marketProvider = MockMarketOddsProvider()
            formProvider = MockFormDataProvider()
            fieldProvider = mockCalendar
            resultsCacheClearing = nil
        } else {
            let puntersEdge = PuntersEdgeClient()
            calendarProvider = puntersEdge
            marketProvider = puntersEdge
            formProvider = puntersEdge
            fieldProvider = puntersEdge
            resultsCacheClearing = puntersEdge
        }
    }

    /// True when the app is the host process for unit tests (Xcode sets
    /// `XCTestConfigurationFilePath` in the host's environment). UI tests run
    /// the app as a separate process without it; they opt in with
    /// `useMockDataArgument` instead.
    static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Launch argument UI tests pass to get sample data and an empty store.
    static let useMockDataArgument = "-useMockData"

    /// True when this launch must use sample data and an in-memory store:
    /// unit tests, or (Debug builds only) a launch with `useMockDataArgument`.
    static var usesIsolatedTestData: Bool {
        if isRunningUnitTests { return true }
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(useMockDataArgument)
        #else
        // Security: Release builds ignore the argument, so a launch flag can
        // never switch a real install onto sample data.
        return false
        #endif
    }

    /// Builds the launch environment: live providers when a PuntersEdge key is
    /// stored, otherwise mocks. Also upgrades stored credentials' Keychain
    /// accessibility (see `APICredentials.upgradeStoredAccessibility()`).
    ///
    /// On the first launch of a fresh install it first deletes credentials left
    /// in the Keychain by a previous install.
    ///
    /// Under tests (`usesIsolatedTestData`) it always returns mocks and leaves
    /// the Keychain alone.
    ///
    /// - Returns: The environment for the app's lifetime.
    static func bootstrap() -> AppEnvironment {
        // Security: tests must never use the real credentials or spend
        // PuntersEdge credits — they get sample data only.
        if usesIsolatedTestData {
            return AppEnvironment(useMocks: true)
        }
        // Security: iOS keeps Keychain items after the app is deleted, so a
        // fresh install must not inherit the previous install's credentials.
        // A failed delete is ignored: the worst case is the old behaviour.
        if AppPreferences.consumeIsFreshInstall() {
            try? APICredentials.deleteAll()
        }
        // Security: move credentials saved by older builds to this-device-only,
        // and delete the Betfair sign-in details older builds kept (a failed
        // delete is retried next launch). Off the main thread: Keychain
        // writes shouldn't delay launch, and nothing at launch needs them.
        Task.detached(priority: .utility) {
            APICredentials.upgradeStoredAccessibility()
            try? APICredentials.deleteLegacyBetfairCredentials()
        }
        return forCurrentCredentials()
    }

    /// Live providers when a PuntersEdge key is saved, otherwise sample data
    /// (always sample data under tests). Called at launch and again after a
    /// key is saved or Delete All, so a new key works without a restart.
    static func forCurrentCredentials() -> AppEnvironment {
        if usesIsolatedTestData { return AppEnvironment(useMocks: true) }
        let hasCalendarCredentials = (APICredentials.puntersEdgeAPIKey?.isEmpty == false)
        return AppEnvironment(useMocks: !hasCalendarCredentials)
    }
}
