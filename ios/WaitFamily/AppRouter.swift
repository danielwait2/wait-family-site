import Foundation
import Observation

/// Which tab is showing, what is open in it, and the filters on the recipe list.
@MainActor
@Observable
final class AppRouter {
    enum Tab: Hashable { case home, recipes, plan, saved, stories }

    enum AddRequest: Identifiable, Hashable {
        case new
        case file(URL)
        /// Only for a recipe that exists just on this phone.
        case edit(Recipe)

        var id: Self { self }
    }

    var tab = Tab.home
    /// The add-a-recipe sheet, when it is open.
    var adding: AddRequest?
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

    /// Closes the add-a-recipe sheet and shows what was just kept on the phone.
    func showSaved(_ recipe: Recipe? = nil) {
        adding = nil
        savedPath = recipe.map { [$0] } ?? []
        tab = .saved
    }
}
