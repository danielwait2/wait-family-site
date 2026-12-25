import Foundation
import SwiftUI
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

struct PhotoLoaderTests {
    @Test func loadsPhotosStoredInsideTheRecipe() async throws {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }
        let url = try #require(URL(string: "data:image/png;base64,\(png.base64EncodedString())"))
        #expect(await PhotoLoader.image(at: url, maxPixels: 4) != nil)
    }
}

@MainActor
struct CookModeTests {
    @Test func keepsTheScreenOnOnlyWhileOpen() async throws {
        let json = #"{"id":1,"title":"Soup","steps":["Boil for 5 minutes","Serve"]}"#
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: CookModeView(session: .init(recipe: recipe, factor: 1))
                .environment(CookProgress(defaults: try #require(UserDefaults(suiteName: "cook-mode-test"))))
                .environment(KitchenTimers.shared)
        )
        window.makeKeyAndVisible()
        #expect(await becomesTrue { UIApplication.shared.isIdleTimerDisabled })
        window.rootViewController = UIViewController()
        #expect(await becomesTrue { !UIApplication.shared.isIdleTimerDisabled })
        window.isHidden = true
    }

    private func becomesTrue(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<50 where !condition() { try? await Task.sleep(for: .milliseconds(100)) }
        return condition()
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
