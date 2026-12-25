import Observation

/// Which tab is showing, what is open in it, and the filters on the recipe list.
@MainActor
@Observable
final class AppRouter {
    enum Tab: Hashable { case home, recipes, saved, stories }

    var tab = Tab.home
    var homePath: [Recipe] = []
    var recipesPath: [Recipe] = []
    var savedPath: [Recipe] = []
    var filter = RecipeFilter()

    /// Jumps to the recipe list showing only what matches the filter.
    func showRecipes(_ filter: RecipeFilter = RecipeFilter()) {
        self.filter = filter
        recipesPath = []
        tab = .recipes
    }
}
