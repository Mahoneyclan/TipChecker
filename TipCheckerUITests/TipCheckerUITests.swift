// TipCheckerUITests.swift
// TipCheckerUITests
//
// UI tests for the critical flows: launch, logging a tip, settling it,
// and the Delete All confirmation.

import XCTest

/// UI tests on sample data. Main-actor isolated because `XCUIApplication` is.
/// `-useMockData` keeps every run off real credentials, live APIs and saved
/// history (see `AppEnvironment.usesIsolatedTestData`).
@MainActor
final class TipCheckerUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-useMockData"]
        app.launch()
        return app
    }

    /// The first element of any type whose label contains `text`. Why: a
    /// SwiftUI row inside a button or link is often exposed as one element
    /// with a combined label, not as separate static texts.
    private func element(in app: XCUIApplication, labelContaining text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Launches the app and checks the Races tab and sample-data banner appear.
    func testAppLaunches() {
        let app = launch()
        XCTAssertTrue(app.tabBars.buttons["Races"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Showing sample races. Add a free PuntersEdge key for live races."].waitForExistence(timeout: 5))
    }

    /// Opens the sample race, taps a runner, and checks the tip is logged,
    /// then settles it from History and checks the row shows the win.
    func testLoggingATipThenSettlingIt() {
        let app = launch()

        XCTAssertTrue(app.staticTexts["Randwick"].waitForExistence(timeout: 10))
        // Each course card has a button per race, labelled "Race 7, starts …".
        let race = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Race 7,")).firstMatch
        XCTAssertTrue(race.waitForExistence(timeout: 5))
        race.tap()

        let runner = app.buttons["Set Better Value as friend's tip"]
        XCTAssertTrue(runner.waitForExistence(timeout: 10))
        runner.tap()
        XCTAssertTrue(app.staticTexts["Logged to History"].waitForExistence(timeout: 5))

        app.tabBars.buttons["History"].tap()
        let row = element(in: app, labelContaining: "Better Value")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        XCTAssertTrue(app.navigationBars["Settle Result"].waitForExistence(timeout: 5))
        for (field, number) in [("1st", "2"), ("2nd", "1"), ("3rd", "3")] {
            app.textFields[field].tap()
            app.textFields[field].typeText(number)
        }
        app.navigationBars["Settle Result"].buttons["Save"].tap()

        XCTAssertFalse(app.navigationBars["Settle Result"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Won"].waitForExistence(timeout: 5))

        // Logged with odds, so the Scoreboard counts it and shows expected wins.
        XCTAssertTrue(element(in: app, labelContaining: "Friend: wins 100%, 1 of 1.").waitForExistence(timeout: 5))
        XCTAssertTrue(element(in: app, labelContaining: "The market expected").exists)
    }

    /// Delete All asks first, and Cancel deletes nothing.
    ///
    /// Why not confirm: Delete All also clears the Keychain, the results
    /// cache and preferences, which are shared with the simulator's normal
    /// (non-test) runs; confirming here would wipe them.
    func testDeleteAllAsksFirst() {
        let app = launch()
        app.tabBars.buttons["Settings"].tap()

        let deleteButton = app.buttons["Delete All My Data"]
        for _ in 0..<6 where !deleteButton.isHittable {
            app.swipeUp()
        }
        deleteButton.tap()

        let alert = app.alerts["Delete all your data?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.buttons["Delete Everything"].exists)
        alert.buttons["Cancel"].tap()

        XCTAssertFalse(alert.waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Deleted. Close and reopen the app to finish."].exists)
    }

    /// The calendar offers the last day races are listed for (3 days ahead),
    /// whatever the phone's own time zone. It can only fail on a Mac or phone
    /// set behind Sydney time, such as Brisbane in summer.
    func testCalendarOffersTheLastDayAhead() throws {
        var sydney = Calendar(identifier: .gregorian)
        sydney.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        let lastDay = try XCTUnwrap(sydney.date(byAdding: .day, value: 3, to: .now))
        let label = DateFormatter()
        label.locale = Locale(identifier: "en_AU")
        label.timeZone = sydney.timeZone
        label.dateFormat = "EEEE d MMMM"

        let app = XCUIApplication()
        app.launchArguments = ["-useMockData", "-AppleLanguages", "(en-AU)", "-AppleLocale", "en_AU"]
        app.launch()
        XCTAssertTrue(app.buttons["Pick a date"].waitForExistence(timeout: 10))
        app.buttons["Pick a date"].tap()
        let day = app.buttons[label.string(from: lastDay)]
        if !day.waitForExistence(timeout: 3) {
            app.buttons["Next Month"].tap()
        }
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(day.isEnabled)

        // Picking it must stick: the calendar button names the chosen day.
        day.tap()
        app.buttons["Done"].tap()
        label.locale = Locale(identifier: "en_US_POSIX")
        label.dateFormat = "EEE d"
        let chosen = app.buttons["Pick a date, \(label.string(from: lastDay)) selected"]
        XCTAssertTrue(chosen.waitForExistence(timeout: 5))

        // The screen says which day it's showing, and doesn't call it today.
        label.dateFormat = "EEE d MMMM"
        XCTAssertTrue(app.staticTexts[label.string(from: lastDay)].exists)
        XCTAssertTrue(element(in: app, labelContaining: "Not racing that day").waitForExistence(timeout: 5))
        XCTAssertFalse(element(in: app, labelContaining: "Not racing today").exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}
