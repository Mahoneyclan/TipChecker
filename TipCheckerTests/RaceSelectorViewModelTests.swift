// RaceSelectorViewModelTests.swift
// TipCheckerTests
//
// Tests for the Races tab's loading rules: a failure shows a plain message
// with details, and a later success clears it.

import Foundation
import Testing
@testable import TipChecker

/// Races tab state, with a fake calendar.
@MainActor
struct RaceSelectorViewModelTests {
    @Test func aFailureShowsAPlainMessageAndClearsWhenALoadSucceeds() async {
        let model = RaceSelectorViewModel(calendarProvider: ThrowingCalendar(error: NetworkError.httpStatus(500, body: "boom")))
        await model.load()
        #expect(model.errorMessage != nil)
        #expect(model.errorDetails == "HTTP 500: boom")
        #expect(model.meetings.isEmpty)

        model.replaceCalendarProvider(MockRaceCalendarProvider())
        await model.load()
        #expect(model.errorMessage == nil)
        #expect(model.meetings.count == 1)
    }
}

/// A calendar that always fails with the given error.
private struct ThrowingCalendar: RaceCalendarProviding {
    let error: Error

    func meetings(on date: Date) async throws -> [Meeting] {
        throw error
    }
}
