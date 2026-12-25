import Foundation
import Testing
import UIKit
@testable import WaitFamily

struct TypefaceTests {
    /// A misspelled or missing font silently falls back to the system font, so check the real names.
    @Test(arguments: [Typeface.display, .body])
    func bundledFontsLoad(typeface: Typeface) {
        #expect(UIFont(name: typeface.postScriptName, size: 17) != nil)
        #expect(typeface.font(size: 17, weight: 600).familyName.hasPrefix(typeface == .display ? "Fraunces" : "Source Sans 3"))
    }
}

@MainActor
struct HomeTests {
    @Test(arguments: [(6, "Good morning"), (11, "Good afternoon"), (17, "Good evening")])
    func greeting(hour: Int, expected: String) throws {
        let date = try #require(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()))
        #expect(HomeView.greeting(at: date) == expected)
    }

    @Test func showingRecipesReplacesTheFilterAndClosesTheOpenRecipe() {
        let router = AppRouter()
        router.filter.query = "soup"
        router.showRecipes(RecipeFilter(category: .dessert))
        #expect(router.tab == .recipes)
        #expect(router.filter == RecipeFilter(category: .dessert))
        #expect(router.recipesPath.isEmpty)
    }
}
