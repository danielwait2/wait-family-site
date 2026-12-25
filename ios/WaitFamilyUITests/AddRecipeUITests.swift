import XCTest

/// Adds recipes that stay on the phone. WAIT_FAMILY_FAKE_POSTS keeps the submission off the live site.
final class AddRecipeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testPasteKeepEditSendAndDelete() {
        let app = launch()
        capture("1-ways-to-add")
        // The row is read aloud with the line under it, so match only how it starts.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paste the text")).firstMatch.tap()
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.typeText("Test Rolls\nServes 12\nIngredients\n3 cups flour\n1 cup milk\nDirections\nMix well.\nBake 20 minutes.")
        app.buttons["Continue"].tap()
        XCTAssertTrue(field("recipe-name", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(field("recipe-name", in: app).value as? String, "Test Rolls")
        capture("2-check-it-over")

        tap("Keep on my phone", in: app)
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Share recipe"].exists)
        capture("3-kept-on-phone")

        app.buttons["Edit recipe"].tap()
        XCTAssertTrue(field("recipe-name", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(scrollTo(field("recipe-story", in: app), in: app))
        field("recipe-story", in: app).tap()
        field("recipe-story", in: app).typeText("A test")
        tap("Send to the family", in: app)
        XCTAssertTrue(app.staticTexts["Thank you!"].waitForExistence(timeout: 10))
        capture("4-sent")
        app.buttons["Done"].tap()

        app.buttons["Edit recipe"].tap()
        tap("Delete from my phone", in: app)
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 5))
    }

    /// Reads a public recipe page and discards it.
    @MainActor
    func testImportFromALink() {
        let app = launch()
        let link = app.textFields["recipe-link"]
        link.tap()
        link.typeText("https://www.kingarthurbaking.com/recipes/classic-birthday-cake-recipe\n")
        XCTAssertTrue(field("recipe-name", in: app).waitForExistence(timeout: 40))
        capture("5-imported-from-a-link")
        app.buttons["Cancel"].tap()
        app.alerts.buttons["Discard"].tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["WAIT_FAMILY_FAKE_POSTS"] = "1"
        app.launch()
        app.buttons["Recipes"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Add a recipe"].waitForExistence(timeout: 10))
        app.buttons["Add a recipe"].tap()
        XCTAssertTrue(app.textFields["recipe-link"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func field(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[name].firstMatch
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 where !element.exists || !element.isHittable { app.swipeUp() }
        return element.exists && element.isHittable
    }

    @MainActor
    private func tap(_ button: String, in app: XCUIApplication) {
        XCTAssertTrue(scrollTo(app.buttons[button], in: app))
        app.buttons[button].tap()
    }

    @MainActor
    private func capture(_ name: String) {
        _ = XCTWaiter.wait(for: [expectation(description: "settle")], timeout: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
