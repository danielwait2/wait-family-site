import SwiftUI

@main
struct WaitFamilyApp: App {
    @State private var store = RecipeStore()
    @State private var router = AppRouter()

    init() {
        // Room for recipe photos, so scrolling back through the list doesn't download them again.
        URLCache.shared = URLCache(memoryCapacity: 20 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
        }
    }
}
