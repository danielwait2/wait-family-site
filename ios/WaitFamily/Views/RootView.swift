import SwiftUI

struct RootView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house", value: AppRouter.Tab.home) {
                NavigationStack(path: $router.homePath) {
                    HomeView().recipeDestination()
                }
            }
            Tab("Recipes", systemImage: "book.closed", value: AppRouter.Tab.recipes) {
                NavigationStack(path: $router.recipesPath) {
                    RecipesView().recipeDestination()
                }
            }
        }
        .tint(.accent)
        .preferredColorScheme(.light)
        .task(id: scenePhase) {
            if scenePhase == .active { await store.refreshIfStale() }
        }
    }
}

private extension View {
    func recipeDestination() -> some View {
        navigationDestination(for: Recipe.self) { RecipeDetailView(recipe: $0) }
    }
}
