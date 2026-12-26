import SwiftUI

struct RootView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(SavedRecipes.self) private var saved
    @Environment(MealPlan.self) private var plan
    @Environment(KitchenTimers.self) private var timers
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
            Tab("Plan", systemImage: "calendar", value: AppRouter.Tab.plan) {
                NavigationStack {
                    MealPlanView()
                        .timerTray()
                        .navigationDestination(for: MealPlanView.Opened.self) {
                            RecipeDetailView(recipe: $0.recipe, scale: $0.scale).timerTray()
                        }
                }
            }
            Tab("Saved", systemImage: "bookmark", value: AppRouter.Tab.saved) {
                NavigationStack(path: $router.savedPath) {
                    SavedView().recipeDestination()
                }
            }
            Tab("Stories", systemImage: "text.bubble", value: AppRouter.Tab.stories) {
                NavigationStack {
                    StoriesView()
                        .timerTray()
                        .navigationDestination(for: BlogPost.self) { BlogPostView(post: $0).timerTray() }
                }
            }
        }
        .tint(.accent)
        .sheet(item: $router.adding) { AddRecipeView(request: $0) }
        .onOpenURL { url in
            if url.isFileURL { router.adding = .file(url) }
        }
        .preferredColorScheme(.light)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if let inbox = SharedInbox.shared { saved.collect(from: inbox) }
            await store.refreshIfStale()
            await saved.downloadMissingPhotos()
        }
        .task { await timers.followAlarms() }
        .onChange(of: store.recipes) { _, latest in
            saved.update(from: latest)
            plan.update(from: latest)
            Task { await saved.downloadMissingPhotos() }
        }
        // Recipes that exist only on this phone are edited in Saved.
        .onChange(of: saved.recipes.filter(\.isOnlyOnPhone)) { _, edited in plan.update(from: edited) }
    }
}

private extension View {
    func recipeDestination() -> some View {
        timerTray()
            .navigationDestination(for: Recipe.self) { RecipeDetailView(recipe: $0).timerTray() }
    }
}
