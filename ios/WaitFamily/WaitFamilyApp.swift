import SwiftUI

@main
struct WaitFamilyApp: App {
    @State private var store = RecipeStore()
    @State private var router = AppRouter()
    @State private var progress = CookProgress()
    @State private var stories = RemoteList<FamilyStory> { try await RecipeAPI().familyStories() }
    @State private var posts = RemoteList<BlogPost> { try await RecipeAPI().blogPosts() }
    @State private var saved = SavedRecipes(
        folder: .applicationSupportDirectory.appending(path: "SavedRecipes"),
        downloadPhoto: PhotoLoader.data(at:)
    )

    @State private var plan = MealPlan(folder: .applicationSupportDirectory.appending(path: "MealPlan"))

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["WAIT_FAMILY_OFFLINE"] != nil { URLProtocol.registerClass(NoConnection.self) }
        if ProcessInfo.processInfo.environment["WAIT_FAMILY_FAKE_POSTS"] != nil { URLProtocol.registerClass(FakePosts.self) }
        #endif
        // Room for recipe photos, so scrolling back through the list doesn't download them again.
        URLCache.shared = URLCache(memoryCapacity: 20 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .environment(saved)
                .environment(plan)
                .environment(progress)
                .environment(stories)
                .environment(posts)
                .environment(KitchenTimers.shared)
        }
    }
}

#if DEBUG
/// Fails every web request, so tests can check what works without a connection.
private final class NoConnection: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        ["http", "https"].contains(request.url?.scheme)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

/// Answers "I made this" and new recipes on the phone, so tests can submit without adding anything to the live site.
private final class FakePosts: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.httpMethod == "POST" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"likes":12,"notePending":true}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
