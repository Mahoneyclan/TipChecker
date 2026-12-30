// ScreenshotTests.swift
// TipCheckerScreenshots
//
// Takes the App Store screenshots with sample races. It has its own target and
// scheme (TipCheckerScreenshots), so it isn't part of the normal test runs.
// Each screenshot is attached to the test result.

import XCTest

@MainActor
final class ScreenshotTests: XCTestCase {
    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let inTabBar = app.tabBars.buttons[name]
        return inTabBar.exists ? inTabBar : app.buttons[name].firstMatch
    }

    func testAppStoreScreenshots() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-useMockData", "-sampleCoffees", "-AppleLanguages", "(en-AU)", "-AppleLocale", "en_AU"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Randwick"].waitForExistence(timeout: 15))
        shot(app, "1-races")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Race 7,")).firstMatch.tap()
        let runner = app.buttons["Set Better Value as friend's tip"]
        XCTAssertTrue(runner.waitForExistence(timeout: 10))
        runner.tap()
        XCTAssertTrue(app.staticTexts["Logged to History"].waitForExistence(timeout: 5))
        shot(app, "2-race")

        tab(app, "Tipster").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Better Value")).firstMatch.waitForExistence(timeout: 5))
        shot(app, "3-tipster")

        tab(app, "Settings").tap()
        let coffee = app.buttons["Coffee and cake, $9.99"]
        for _ in 0..<6 where !coffee.isHittable { app.swipeUp() }
        XCTAssertTrue(coffee.isHittable)
        shot(app, "4-support")
    }
}
