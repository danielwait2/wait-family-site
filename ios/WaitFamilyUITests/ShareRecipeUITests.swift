import XCTest

/// Shares, prints and "makes" a recipe from the live site. WAIT_FAMILY_FAKE_POSTS keeps the submission on the phone.
final class ShareRecipeUITests: XCTestCase {
    private let recipe = "Thai Lettuce Wraps"

    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testMadeThisAfterCooking() {
        let app = launch()
        app.buttons["Start cooking"].tap()
        let done = app.buttons["Done"]
        for _ in 0..<20 where !done.exists { app.buttons["Next"].tap(); sleep(1) }
        done.tap()

        let name = app.textFields["Your name (optional)"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Test Cook")
        let note = app.descendants(matching: .any)["How did it go? (optional)"].firstMatch
        note.tap()
        note.typeText("Everyone had seconds.")
        capture("1-made-this-form")
        app.swipeUp()
        app.buttons["I made it!"].tap()
        XCTAssertTrue(app.staticTexts["Thank you!"].waitForExistence(timeout: 10))
        capture("2-thank-you")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Made 12 times by the family"].waitForExistence(timeout: 5))
        capture("3-recipe-after")
        let button = app.buttons["I made this"]
        for _ in 0..<8 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable)
        capture("4-made-this-section")
    }

    @MainActor
    func testShareAndPrint() {
        let app = launch()
        app.buttons["Share recipe"].tap()
        capture("5-share", settle: 6)
        app.terminate()

        let again = launch()
        again.buttons["Print recipe"].tap()
        capture("6-print", settle: 8)
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["WAIT_FAMILY_FAKE_POSTS"] = "1"
        app.launch()
        app.buttons["Recipes"].firstMatch.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText(recipe + "\n")
        let card = app.buttons.matching(identifier: "recipe-card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func capture(_ name: String, settle: TimeInterval = 2) {
        _ = XCTWaiter.wait(for: [expectation(description: "settle")], timeout: settle)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
