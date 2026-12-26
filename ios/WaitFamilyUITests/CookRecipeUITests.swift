import XCTest

/// Saves and cooks a recipe from the live site. It only reads from the site; saves and checkmarks stay on the phone.
final class CookRecipeUITests: XCTestCase {
    /// Has a step that takes 1-2 minutes.
    private let recipe = "Thai Lettuce Wraps"

    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testSavedRecipeOpensOffline() {
        let app = XCUIApplication()
        app.launch()
        open(recipe, in: app)
        if app.buttons["Remove from saved"].exists { app.buttons["Remove from saved"].tap() }
        app.buttons["Save recipe"].tap()
        XCTAssertTrue(app.buttons["Remove from saved"].waitForExistence(timeout: 5))
        capture("1-saved-bookmark", settle: 5)

        app.terminate()
        app.launchEnvironment["WAIT_FAMILY_OFFLINE"] = "1"
        app.launch()
        app.buttons["Saved"].firstMatch.tap()
        let row = app.buttons.matching(identifier: "saved-recipe").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You’re offline. Everything here still works."].waitForExistence(timeout: 10))
        capture("2-saved-offline")
        row.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
        capture("3-recipe-offline")
    }

    @MainActor
    func testCheckmarksCookModeAndTimer() {
        let app = XCUIApplication()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launch()
        open(recipe, in: app)
        app.swipeUp()
        if app.buttons["Clear checkmarks"].exists { app.buttons["Clear checkmarks"].tap() }
        app.buttons["Make more"].tap()
        let first = app.buttons.matching(identifier: "ingredient").firstMatch
        first.tap()
        XCTAssertEqual(first.value as? String, "Checked")
        capture("4-checked-and-scaled")

        app.swipeDown()
        app.buttons["Start cooking"].tap()
        XCTAssertTrue(app.staticTexts["cook-step-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Close cook mode"].exists)
        capture("5-cook-mode")
        let start = app.buttons["Start 1 min timer"].firstMatch
        for _ in 0..<12 where !start.isHittable { app.buttons["Next"].tap(); sleep(1) }
        start.tap()
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        if app.alerts["Timers need your permission"].exists {
            turnOnAlarmsInSettings(from: app)
            start.tap()
        }
        XCTAssertTrue(app.staticTexts["timer-countdown"].waitForExistence(timeout: 10))
        capture("6-cook-timer")

        // The timer has to ring with the phone locked.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(3)
        XCUIDevice.shared.press(.home)
        capture("7-lock-screen-countdown")
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        let ringing = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "1 min is up")).firstMatch
        XCTAssertTrue(ringing.waitForExistence(timeout: 90))
        capture("8-ringing-on-lock-screen")
    }

    /// Speech recognition doesn't run in the simulator, so the app hears a script instead.
    @MainActor
    func testHandsFreeCookMode() {
        let app = XCUIApplication()
        app.launchEnvironment["WAIT_FAMILY_FAKE_SPEECH"] = "next|step 3|is that the butter|go back|ingredients|close|step 50"
        app.launch()
        open(recipe, in: app)
        app.swipeUp()
        if app.buttons["Clear checkmarks"].exists { app.buttons["Clear checkmarks"].tap() }
        app.swipeDown()
        app.buttons["Start cooking"].tap()
        XCTAssertTrue(app.staticTexts["cook-step-1"].waitForExistence(timeout: 5))
        capture("9-hands-free-off")
        app.buttons["Go hands-free"].tap()
        XCTAssertTrue(app.staticTexts["Listening"].waitForExistence(timeout: 3))
        capture("10-hands-free-listening", settle: 1)
        for step in ["cook-step-2", "cook-step-3", "cook-step-2"] {
            let title = app.staticTexts[step]
            let isShown = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: title)
            wait(for: [isShown], timeout: 15)
        }
        capture("11-hands-free-moved", settle: 1)
        XCTAssertTrue(app.navigationBars["Ingredients"].waitForExistence(timeout: 10))
        capture("12-hands-free-ingredients", settle: 1)
        XCTAssertTrue(app.navigationBars["Ingredients"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "This recipe has")).firstMatch
            .waitForExistence(timeout: 10))
        capture("13-hands-free-reply", settle: 0.5)
        app.buttons["Stop listening"].tap()
        XCTAssertTrue(app.buttons["Go hands-free"].waitForExistence(timeout: 3))
    }

    /// The iOS 27 simulator refuses alarms without ever asking, so turn them on the way our alert says to.
    @MainActor
    private func turnOnAlarmsInSettings(from app: XCUIApplication) {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.terminate()
        app.alerts.buttons["Open Settings"].tap()
        let alarms = settings.switches.matching(NSPredicate(format: "label CONTAINS[c] %@", "alarm")).firstMatch
        if !alarms.waitForExistence(timeout: 5) {
            // The simulator can open Settings at its first page instead of ours.
            for name in ["Apps", "Wait Family"] {
                let row = settings.buttons[name].firstMatch
                for _ in 0..<6 where !row.exists || !row.isHittable { settings.swipeUp() }
                row.tap()
            }
        }
        XCTAssertTrue(alarms.waitForExistence(timeout: 10))
        if alarms.value as? String == "0" { alarms.switches.firstMatch.tap() }
        sleep(1)
        XCTAssertEqual(alarms.value as? String, "1")
        app.activate()
        sleep(2) // Taps are lost while the app slides back in.
    }

    @MainActor
    private func open(_ title: String, in app: XCUIApplication) {
        app.buttons["Recipes"].firstMatch.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText(title + "\n")
        let card = app.buttons.matching(identifier: "recipe-card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.staticTexts["recipe-title"].waitForExistence(timeout: 5))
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
