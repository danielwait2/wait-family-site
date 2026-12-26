import XCTest

/// Reads family stories and a blog post on the live site. It never submits anything.
final class StoriesUITests: XCTestCase {
    @MainActor
    func testReadStoriesAndBlog() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        // A finished timer from the cooking test stays on screen, over the first post.
        let stop = app.buttons["Stop timer"].firstMatch
        if stop.waitForExistence(timeout: 2) { stop.tap() }
        app.buttons["Stories"].firstMatch.tap()

        let story = app.descendants(matching: .any).matching(identifier: "family-story").firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 20) || app.staticTexts["No stories yet. Check back soon."].exists)
        capture("1-family")

        app.segmentedControls.buttons["The Wait Room"].tap()
        let post = app.buttons.matching(identifier: "blog-post").firstMatch
        XCTAssertTrue(post.waitForExistence(timeout: 30))
        capture("2-blog")

        // The first chip is All years, and the next is the newest year.
        app.scrollViews.buttons.matching(NSPredicate(format: "label MATCHES %@", "20\\d\\d \\(\\d+\\)")).firstMatch.tap()
        capture("3-year")

        post.tap()
        XCTAssertTrue(app.staticTexts["post-title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Share post"].exists)
        capture("4-post")
        app.swipeUp()
        capture("5-post-more")
    }

    @MainActor
    private func capture(_ name: String) {
        // Gives photos and animations a moment to settle.
        _ = XCTWaiter.wait(for: [expectation(description: "settle")], timeout: 4)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
