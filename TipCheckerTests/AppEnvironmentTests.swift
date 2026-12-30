// AppEnvironmentTests.swift
// TipCheckerTests
//
// Tests that the unit-test host never uses live providers or real credentials.

import Testing
@testable import TipChecker

/// Guards the test-isolation rule in `AppEnvironment.bootstrap()`.
struct AppEnvironmentTests {
    @Test func unitTestsUseMockProvidersNeverLiveOnes() {
        #expect(AppEnvironment.isRunningUnitTests)
        let environment = AppEnvironment.bootstrap()
        #expect(environment.isUsingMockData)
        #expect(environment.calendarProvider is MockRaceCalendarProvider)
        #expect(environment.resultsCacheClearing == nil)
    }
}
