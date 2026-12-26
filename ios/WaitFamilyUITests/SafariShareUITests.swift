import XCTest

/// Shares a public recipe page from Safari, keeps it, and finds it in the app.
final class SafariShareUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testShareFromSafariAndOpenInSaved() throws {
        // Installs the app, so the share sheet offers it.
        let app = XCUIApplication()
        app.launchEnvironment["WAIT_FAMILY_FAKE_POSTS"] = "1"
        app.launch()

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(try XCTUnwrap(URL(string: "https://www.kingarthurbaking.com/recipes/classic-birthday-cake-recipe")))
        XCTAssertTrue(safari.webViews.staticTexts["Classic Birthday Cake"].firstMatch.waitForExistence(timeout: 40))
        // Safari keeps Share behind its Page Menu button when the address bar is compact.
        let share = safari.buttons["Share"].firstMatch
        if !share.waitForExistence(timeout: 3) { safari.buttons["MoreMenuButton"].firstMatch.tap() }
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let wait = safari.cells["Wait Family"].firstMatch
        XCTAssertTrue(wait.waitForExistence(timeout: 10))
        capture("1-share-sheet")
        wait.tap()

        XCTAssertTrue(safari.staticTexts["shared-recipe-title"].waitForExistence(timeout: 20))
        capture("2-check-it-over")
        safari.buttons["Keep on my phone"].tap()
        XCTAssertTrue(safari.staticTexts["It’s on your phone"].waitForExistence(timeout: 5))
        capture("3-kept")
        safari.buttons["Done"].tap()

        app.activate()
        app.buttons["Saved"].firstMatch.tap()
        let saved = app.buttons.matching(identifier: "saved-recipe").firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.label.contains("Birthday Cake"))
        capture("4-in-saved")
        saved.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        capture("5-recipe")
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
