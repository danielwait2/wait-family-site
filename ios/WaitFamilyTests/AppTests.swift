import Foundation
import PDFKit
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
    private let png = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        .pngData { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }

    @Test func loadsSavedPhotos() async throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(await PhotoLoader.image(at: file, maxPixels: 4) != nil)
    }

    @Test func leavesOutPhotosStoredInsideTheRecipe() async throws {
        let url = try #require(URL(string: "data:image/png;base64,\(png.base64EncodedString())"))
        #expect(await PhotoLoader.image(at: url, maxPixels: 4) == nil)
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

@MainActor
struct RecipePrinterTests {
    /// Letter paper, drawn to a PDF the way a printer would get it.
    private final class Page: UIPrintPageRenderer {
        override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 612, height: 792) }
        override var printableRect: CGRect { paperRect }
    }

    @Test func laysOutEveryStepAcrossPages() async throws {
        let steps = (1...45).map { "Step number \($0) of a long recipe, with enough words that it needs a second line on the printed page." }
        let fields: [String: Any] = [
            "id": 1, "title": "Long Soup", "description": "A family favorite.", "submittedBy": "Test Cook", "serves": 4,
            "prepTime": 10, "ingredients": ["1 cup milk", "Topping:", "2 cups cheese"], "steps": steps,
        ]
        let recipe = try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: fields))
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).jpegData(withCompressionQuality: 0.8) {
            UIColor.orange.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        let printout = RecipePrintout(recipe: recipe, scale: ServingScale(baseServings: 4), photoJPEG: photo)

        let renderer = Page()
        renderer.addPrintFormatter(RecipePrinter.formatter(for: printout), startingAtPageAt: 0)
        #expect(renderer.numberOfPages > 0) // Lays out the pages, which starts loading the photo.
        try await Task.sleep(for: .seconds(1))
        let data = UIGraphicsPDFRenderer(bounds: renderer.paperRect).pdfData { context in
            for page in 0..<renderer.numberOfPages {
                context.beginPage()
                renderer.drawPage(at: page, in: renderer.paperRect)
            }
        }
        Attachment.record(data, named: "printed-recipe.pdf")

        let document = try #require(PDFDocument(data: data))
        #expect((2...5).contains(document.pageCount))
        let text = try #require(document.string)
        #expect(text.contains("Long Soup"))
        #expect(text.contains("Step number 45"))
    }
}

struct PhotoTextTests {
    @Test func readsARecipeCard() async throws {
        let card = "Test Rolls\nIngredients\n3 cups flour\n1 cup milk\nDirections\nMix the flour and milk.\nBake for 20 minutes."
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 900)).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 900))
            (card as NSString).draw(in: CGRect(x: 60, y: 60, width: 800, height: 800), withAttributes: [.font: UIFont.systemFont(ofSize: 48)])
        }
        let draft = TextRecipe.draft(from: try await PhotoText.read([photo]), isPhoto: true)
        #expect(draft.title == "Test Rolls")
        #expect(draft.ingredientLines == ["3 cups flour", "1 cup milk"])
        #expect(draft.stepLines == ["Mix the flour and milk.", "Bake for 20 minutes."])
    }
}
