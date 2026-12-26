import XCTest

/// Adds a recipe from the live site to Reminders on the simulator. Nothing is sent to the site.
final class GroceryUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testAddIngredientsToReminders() {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .reminders)
        app.launch()
        app.buttons["Recipes"].firstMatch.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Thai Lettuce Wraps\n")
        let card = app.buttons.matching(identifier: "recipe-card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()

        // An ingredient checked off in the cooking test would start out as not needed.
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        let clear = app.buttons["Clear checkmarks"]
        if clear.exists {
            for _ in 0..<10 where !clear.isHittable { app.swipeUp() }
            clear.tap()
        }
        openGroceries(in: app)
        let first = app.buttons.matching(identifier: "grocery-line").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertEqual(first.value as? String, "Not needed")
        capture("1-pick-groceries")
        // A list chosen in an earlier run is remembered, but its name is hidden until access is allowed.
        app.buttons["Choose a Reminders list"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons
            .matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        capture("2-permission", settle: 1)
        allow.tap()
        let list = app.buttons.matching(identifier: "reminders-list").firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        capture("3-choose-list")
        let listName = list.label
        list.tap()
        add(in: app)
        capture("4-added")
        app.buttons["Done"].tap()

        // The same ingredients again change nothing.
        openGroceries(in: app)
        app.buttons.matching(identifier: "grocery-line").firstMatch.tap()
        add(in: app)
        XCTAssertEqual(app.staticTexts["grocery-summary"].label, "Everything was already on the list.")

        let reminders = openReminders()
        // The amount is in the notes, which are part of the row's label.
        let garlic = reminders.cells
            .matching(NSPredicate(format: "label BEGINSWITH 'Garlic, Incomplete, 2 cloves garlic, minced'")).firstMatch
        if !garlic.waitForExistence(timeout: 5) {
            reminders.cells.matching(NSPredicate(format: "label BEGINSWITH %@", listName + ",")).firstMatch.tap()
        }
        XCTAssertTrue(garlic.waitForExistence(timeout: 10))
        capture("5-reminders")
    }

    /// Gets past the questions Reminders asks the first time it opens.
    @MainActor
    private func openReminders() -> XCUIApplication {
        let reminders = XCUIApplication(bundleIdentifier: "com.apple.reminders")
        reminders.launch()
        let deny = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons
            .matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        if deny.waitForExistence(timeout: 5) { deny.tap() }
        let welcome = reminders.buttons["Continue"]
        if welcome.waitForExistence(timeout: 2) { welcome.tap() }
        return reminders
    }

    @MainActor
    private func openGroceries(in app: XCUIApplication) {
        let button = app.buttons["Add to grocery list"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        for _ in 0..<10 where !button.isHittable { app.swipeUp() }
        button.tap()
    }

    @MainActor
    private func add(in app: XCUIApplication) {
        let button = app.buttons.matching(NSPredicate(format: "label MATCHES 'Add [0-9]+ to .*'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.staticTexts["grocery-summary"].waitForExistence(timeout: 10))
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
