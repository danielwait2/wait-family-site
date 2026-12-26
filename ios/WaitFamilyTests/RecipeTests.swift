import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import WaitFamily

private func recipe(_ json: String) throws -> Recipe {
    try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
}

private func recipe(
    id: Int = 1, title: String = "Soup", ingredients: String = "[]", category: String = "dinner",
    by: String = "Test Cook", prep: Int = 0, cook: Int = 0, likes: Int = 0
) throws -> Recipe {
    try recipe("""
    {"id":\(id),"title":"\(title)","description":"","ingredients":\(ingredients),"steps":[],"imageUrl":null,
     "category":"\(category)","submittedBy":"\(by)","prepTime":\(prep),"cookTime":\(cook),"serves":4,"likes":\(likes)}
    """)
}

struct RecipeDecodingTests {
    @Test func readsAFullRecipe() throws {
        let value = try recipe("""
        {"id":7,"title":"🥞 german pancakes","description":"Sunday","ingredients":["6 eggs"],"steps":["Bake"],
         "imageUrl":"http://thewaitfamily.com/a.jpg","category":"breakfast","submittedBy":" Test Cook ","prepTime":5,
         "cookTime":20,"serves":null,"likes":2,"status":"approved","createdAt":"2026-01-01 00:00:00"}
        """)
        #expect(value.totalMinutes == 25)
        #expect(value.initial == "G")
        #expect(value.cookFirstName == "Test")
        #expect(value.imageURL?.absoluteString == "https://thewaitfamily.com/a.jpg")
        #expect(value.serves == nil)
        #expect(value.timesMade == 2)
    }

    @Test func toleratesMissingAndMalformedFields() throws {
        let value = try recipe(#"{"id":1,"title":"Soup","ingredients":"salt\nwater","steps":null,"imageUrl":"not a link","serves":0}"#)
        #expect(value.ingredients == ["salt", "water"])
        #expect(value.steps.isEmpty)
        #expect(value.imageURL == nil)
        #expect(value.serves == nil)
    }

    @Test(arguments: [
        "https://www.example.com/a.jpg", "https://thewaitfamily.com.example.com/a.jpg", "data:image/jpeg;base64,/9j/4AAQ",
    ])
    func leavesOutPhotosFromElsewhere(photo: String) throws {
        #expect(try recipe(#"{"id":1,"title":"Soup","imageUrl":"\#(photo)"}"#).imageURL == nil)
    }

    @Test func oneBadRecipeDoesNotHideTheRest() throws {
        let data = Data(#"[{"id":1,"title":"Soup"},{"title":"No id"},{"id":3,"title":"Bread"}]"#.utf8)
        #expect(try JSONDecoder().decode(LenientList<Recipe>.self, from: data).elements.map(\.id) == [1, 3])
    }
}

struct RecipeFormatTests {
    @Test(arguments: [(0, ""), (45, "45 min"), (60, "1 hr"), (95, "1 hr 35 min"), (1440, "1 day"), (4320, "3 days")])
    func minutes(value: Int, expected: String) {
        #expect(RecipeFormat.minutes(value) == expected)
    }

    @Test func headings() {
        #expect(RecipeFormat.isIngredientHeading("For the sauce: "))
        #expect(!RecipeFormat.isIngredientHeading("2 cups:"))
        #expect(!RecipeFormat.isIngredientHeading("1 cup sugar"))
    }
}

struct IngredientScalerTests {
    @Test(arguments: [
        ("1 cup flour", 2.0, "2 cup flour"),
        ("1/4 cup hoisin sauce", 2, "½ cup hoisin sauce"),
        ("1 1/2 cups milk", 2, "3 cups milk"),
        ("1 ½ cups milk", 2, "3 cups milk"),
        ("1½ cups milk", 2, "3 cups milk"),
        ("1-1/2 cups milk", 2, "3 cups milk"),
        ("½ tsp salt", 0.5, "¼ tsp salt"),
        ("1.5 lbs. tomatoes", 2, "3 lbs. tomatoes"),
        ("1 – 2 teaspoons salt", 2, "2–4 teaspoons salt"),
        ("2 to 3 carrots", 2, "4 to 6 carrots"),
        ("1(8-ounce) can chestnuts", 3, "3(8-ounce) can chestnuts"),
        ("12 eggs", 2, "24 eggs"),
        ("1 cup + 3 tablespoons buttermilk", 2, "2 cup + 6 tablespoons buttermilk"),
        ("2+ cups powdered sugar", 2, "4+ cups powdered sugar"),
        ("1/2 cup sour milk (vinegar + milk)", 2, "1 cup sour milk (vinegar + milk)"),
        ("Pinch of salt", 2, "Pinch of salt"),
        ("1 cup flour", 1, "1 cup flour"),
    ])
    func scales(line: String, factor: Double, expected: String) {
        #expect(IngredientScaler.scale(line, by: factor).text == expected)
    }

    @Test func tinyAmountsNeverBecomeZero() {
        #expect(IngredientScaler.format(0.01) == "⅛")
        #expect(IngredientScaler.format(0.98) == "1")
    }
}

struct ServingScaleTests {
    @Test func scalesByServings() {
        var scale = ServingScale(baseServings: 4)
        #expect(!scale.isAdjusted)
        scale.increase()
        #expect(scale.label == "5 servings")
        #expect(scale.factor == 1.25)
        (0..<9).forEach { _ in scale.decrease() }
        #expect(scale.label == "1 serving")
        #expect(!scale.canDecrease)
        scale.reset()
        #expect(scale.factor == 1)
    }

    @Test func scalesByBatchWithoutServings() {
        var scale = ServingScale(baseServings: nil)
        scale.increase()
        #expect(scale.label == "1.5× batch")
        scale.decrease()
        scale.decrease()
        scale.decrease()
        #expect(scale.factor == 0.5)
    }
}

struct RecipeFilterTests {
    @Test func searchesIgnoringCaseAccentsAndOrder() throws {
        let soup = try recipe(title: "Grandma’s Soup", ingredients: #"["1 Jalapeño"]"#)
        #expect(RecipeFilter(query: "SOUP jalapeno").apply(to: [soup]).count == 1)
        #expect(RecipeFilter(query: "grandma's test").apply(to: [soup]).count == 1)
        #expect(RecipeFilter(query: "bread").apply(to: [soup]).isEmpty)
        #expect(!RecipeFilter(query: "  ").isActive)
    }

    @Test func filtersByCategoryAndTime() throws {
        let recipes = [
            try recipe(id: 1, prep: 10, cook: 20),
            try recipe(id: 2, prep: 10, cook: 21),
            try recipe(id: 3),
            try recipe(id: 4, category: "dessert", prep: 5),
        ]
        #expect(RecipeFilter(maxTime: .halfHour).apply(to: recipes).map(\.id) == [1, 4])
        #expect(RecipeFilter(category: .dinner, maxTime: .hour).apply(to: recipes).map(\.id) == [1, 2])
    }
}

@MainActor
struct RecipeStoreTests {
    private static func api(_ status: Int, _ body: String) -> RecipeAPI {
        RecipeAPI { request in
            (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func loadsAndGroupsRecipes() async {
        let body = #"[{"id":1,"title":"A","category":"dinner","likes":1},{"id":4,"title":"B","category":"dessert","likes":3},{"id":3,"title":"C","category":"dinner"}]"#
        let store = RecipeStore(api: Self.api(200, body))
        #expect(store.isLoading)
        await store.refreshIfStale()
        #expect(store.recent.map(\.id) == [1, 4, 3])
        #expect(store.favorites.map(\.id) == [4, 1])
        #expect(store.categories.map(\.category) == [.dinner, .dessert])
        #expect(store.categories.map(\.count) == [2, 1])
    }

    @Test func leavesOutRecipesThatArentReady() async throws {
        #expect(try await Self.api(200, #"[{"id":1,"title":"A"},{"id":42,"title":"B"}]"#).recipes().map(\.id) == [1])
    }

    @Test func reportsServerErrors() async {
        let store = RecipeStore(api: Self.api(500, "{}"))
        await store.refresh()
        #expect(!store.isLoading)
        #expect(store.errorMessage == RecipeAPI.Failure.server.errorDescription)
    }

    @Test func reportsBeingOffline() async {
        let store = RecipeStore(api: RecipeAPI { _ in throw URLError(.notConnectedToInternet) })
        await store.refresh()
        #expect(store.errorMessage == RecipeAPI.Failure.offline.errorDescription)
    }
}
