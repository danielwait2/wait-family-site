import XCTest

/// Walks through the recipe screens against the live site. It only reads, and never submits anything.
final class BrowseRecipesUITests: XCTestCase {
    @MainActor
    func testBrowseFilterAndScale() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Recently added"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["See all recipes"].exists)
        capture("1-home")

        app.buttons["See all recipes"].tap()
        let count = app.staticTexts["recipe-count"]
        XCTAssertTrue(count.waitForExistence(timeout: 20))
        capture("2-recipes")

        let everything = count.label
        app.buttons["30 min or less"].tap()
        XCTAssertTrue(app.buttons["Clear filters"].waitForExistence(timeout: 5))
        capture("3-filtered")
        app.buttons["Clear filters"].tap()
        XCTAssertEqual(count.label, everything)

        app.buttons.matching(identifier: "recipe-card").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        capture("4-recipe")

        app.swipeUp()
        let servings = app.staticTexts["serving-label"]
        XCTAssertTrue(servings.waitForExistence(timeout: 5))
        let original = servings.label
        app.buttons["Make more"].tap()
        XCTAssertNotEqual(servings.label, original)
        capture("5-scaled")

        app.segmentedControls.buttons["Steps"].tap()
        capture("6-steps")
    }

    @MainActor
    private func capture(_ name: String) {
        // Gives photos and animations a moment to settle.
        _ = XCTWaiter.wait(for: [expectation(description: "settle")], timeout: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
