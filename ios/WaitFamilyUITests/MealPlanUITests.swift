import XCTest

/// Plans two recipes from the live site. It only reads from the site; the plan stays on the phone.
final class MealPlanUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testPlanAWeekAndShopForIt() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Plan"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Meal plan"].waitForExistence(timeout: 10))
        removeAllMeals(in: app)
        capture("1-empty-plan")

        // Add one to today from the plan.
        app.buttons.matching(identifier: "add-meal").firstMatch.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let pick = app.buttons.matching(identifier: "pick-recipe").firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 20))
        capture("2-pick-a-recipe")
        search.tap()
        search.typeText("Thai Lettuce Wraps\n")
        pick.tap()
        let meals = app.buttons.matching(identifier: "planned-meal")
        XCTAssertTrue(meals.firstMatch.waitForExistence(timeout: 5))

        // Make more of it, the day after tomorrow.
        app.buttons.matching(identifier: "change-meal").firstMatch.tap()
        app.buttons["Make more"].tap()
        let amount = app.staticTexts["serving-label"].label
        app.buttons.matching(identifier: "plan-day").element(boundBy: 2).tap()
        capture("3-change-a-meal")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Add groceries for 1 meal"].waitForExistence(timeout: 5))

        // The recipe opens at the planned amount, and can be planned again from there.
        meals.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["planned-day"].waitForExistence(timeout: 5))
        capture("4-planned-recipe")
        app.buttons["Plan this meal"].tap()
        XCTAssertTrue(app.staticTexts["serving-label"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(identifier: "serving-label").allElementsBoundByIndex.contains { $0.label == amount })
        app.buttons["Add"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Add groceries for 2 meals"].waitForExistence(timeout: 5))
        XCTAssertEqual(meals.count, 2)
        capture("5-planned-week")

        app.buttons["Add groceries for 2 meals"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "grocery-line").firstMatch.waitForExistence(timeout: 5))
        capture("6-groceries")
        app.buttons["Cancel"].tap()

        // The plan and its recipes are still there without a connection.
        app.terminate()
        app.launchEnvironment["WAIT_FAMILY_OFFLINE"] = "1"
        app.launch()
        app.buttons["Plan"].firstMatch.tap()
        XCTAssertTrue(meals.firstMatch.waitForExistence(timeout: 10))
        meals.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        removeAllMeals(in: app)
        XCTAssertFalse(app.buttons["Add groceries for 2 meals"].exists)
    }

    @MainActor
    private func removeAllMeals(in app: XCUIApplication) {
        let change = app.buttons.matching(identifier: "change-meal")
        for _ in 0..<20 where change.firstMatch.waitForExistence(timeout: 2) {
            let left = change.count
            change.firstMatch.tap()
            let remove = app.buttons["Remove from plan"]
            XCTAssertTrue(remove.waitForExistence(timeout: 5))
            for _ in 0..<8 where !remove.isHittable { app.swipeUp() }
            remove.tap()
            let fewer = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count < %d", left), object: change)
            XCTAssertEqual(XCTWaiter.wait(for: [fewer], timeout: 5), .completed)
        }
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
