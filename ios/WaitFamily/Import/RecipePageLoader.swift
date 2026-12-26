import WebKit

/// Opens a recipe page out of sight, the way Safari would, and reads the recipe in it.
/// A real web view is used because many recipe sites build the page with scripts or turn away plain downloads.
@MainActor
enum RecipePageLoader {
    enum Failure: LocalizedError {
        case unreachable, noRecipe

        var errorDescription: String? {
            switch self {
            case .unreachable: "That page couldn’t be opened. Check the link and your connection."
            case .noRecipe: "No recipe was found on that page. Copy the recipe from the page, then use “Paste the text” under Add a recipe."
            }
        }
    }

    private static let script = """
    Array.from(document.querySelectorAll('script[type="application/ld+json"]')).map(function (tag) { return tag.textContent; })
    """

    static func draft(at url: URL) async throws -> RecipeDraft {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        let watcher = PageWatcher()
        webView.navigationDelegate = watcher
        defer { webView.stopLoading() }
        webView.load(URLRequest(url: url, timeoutInterval: 20))

        // Ads can keep a page loading for a long time, so look for the recipe while it loads.
        let deadline = ContinuousClock.now + .seconds(25)
        var checksAfterLoading = 0
        while ContinuousClock.now < deadline, checksAfterLoading < 6 {
            try await Task.sleep(for: .milliseconds(400))
            if watcher.hasFailed { throw Failure.unreachable }
            guard watcher.hasOpened else { continue }
            if watcher.hasFinished { checksAfterLoading += 1 }
            let blocks = try? await webView.evaluateJavaScript(script) as? [String]
            if let draft = WebRecipe.draft(from: blocks ?? [], page: webView.url ?? url) { return draft }
        }
        throw watcher.hasOpened ? Failure.noRecipe : Failure.unreachable
    }
}

@MainActor
private final class PageWatcher: NSObject, WKNavigationDelegate {
    private(set) var hasOpened = false
    private(set) var hasFinished = false
    private(set) var hasFailed = false

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        hasOpened = true
        hasFinished = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { hasFinished = true }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // A redirect cancels the page before it, and a later failure doesn't matter once something is open.
        if !hasOpened, (error as? URLError)?.code != .cancelled { hasFailed = true }
    }
}
