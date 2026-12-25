import SwiftUI

@main
struct WaitFamilyApp: App {
    @State private var store = RecipeStore()
    @State private var router = AppRouter()
    @State private var progress = CookProgress()
    @State private var saved = SavedRecipes(
        folder: .applicationSupportDirectory.appending(path: "SavedRecipes"),
        downloadPhoto: PhotoLoader.data(at:)
    )

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["WAIT_FAMILY_OFFLINE"] != nil { URLProtocol.registerClass(NoConnection.self) }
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
                .environment(progress)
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
#endif
