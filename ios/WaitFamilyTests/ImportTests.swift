import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import WaitFamily

struct RecipeFieldsTests {
    @Test(arguments: [
        ("PT1H30M", 90), ("P0DT0H45M", 45), ("PT90M", 90), ("P1DT2H", 1560), ("1 hr 30 min", 90), ("1 hour", 60),
        ("1 ½ hours", 90), ("½ hour", 30), ("20-25 minutes", 20), ("1:15", 75), ("35", 35), ("PT0M", nil),
        ("overnight", nil), ("", nil), ("400 days", nil),
    ] as [(String, Int?)])
    func minutes(text: String, expected: Int?) { #expect(RecipeFields.minutes(text) == expected) }

    @Test(arguments: [
        ("4", 4), ("Serves 4-6", 4), ("4 - 6", 4), ("8 servings", 8), ("24 cookies", nil), ("1 loaf", nil), ("", nil),
    ] as [(String, Int?)])
    func servings(text: String, expected: Int?) { #expect(RecipeFields.servings(text) == expected) }

    @Test func categories() {
        #expect(RecipeFields.category("Side Dish, Dinner") == .side)
        #expect(RecipeFields.category("Main Course") == .dinner)
        #expect(RecipeFields.category("Quick & easy") == nil)
        #expect(RecipeFields.category("Pineapple") == nil)
    }
}

struct WebRecipeTests {
    private let page = URL(string: "https://www.example.com/soup")!

    @Test func readsARecipeInsideAGraphWithoutTheSitesStoryOrPhoto() throws {
        let block = """
        {"@context":"https://schema.org","@graph":[{"@type":"WebPage"},{"@type":["Recipe","NewsArticle"],
         "name":"Mom&#39;s Soup","description":"A long story","image":"https://example.com/a.jpg",
         "recipeIngredient":["1 &frac12; cups water","2 tsp <b>salt</b>"],"prepTime":"PT10M","cookTime":"PT1H",
         "recipeYield":["6","6 bowls"],"recipeCategory":["Side Dish"],
         "recipeInstructions":[{"@type":"HowToStep","text":"Boil the water."},
          {"@type":"HowToSection","name":"To finish","itemListElement":[{"@type":"HowToStep","text":"Add salt."},{"@type":"HowToStep","text":"Serve."}]}]}]}
        """
        let draft = try #require(WebRecipe.draft(from: ["not json", #"{"@type":"Organization"}"#, block], page: page))
        #expect(draft.title == "Mom's Soup")
        #expect(draft.ingredientLines == ["1 ½ cups water", "2 tsp salt"])
        #expect(draft.stepLines == ["Boil the water.", "To finish: Add salt.", "Serve."])
        #expect([draft.prepTime, draft.cookTime, draft.serves] == [10, 60, 6])
        #expect(draft.category == .side)
        #expect(draft.story == "Found on example.com")
        #expect(draft.recipe(id: -1).imageURL == nil)
        #expect(draft.problem(for: .family) == nil)
    }

    @Test func readsOlderPagesWithOneBlockOfStepsAndRawLineBreaks() throws {
        let block = "[{\"@type\":\"http://schema.org/Recipe\",\"name\":\"Toast\",\"recipeIngredient\":[\"Bread\"],\"recipeInstructions\":\"<p>Toast\n it.</p><p>Eat it.</p>\",\"totalTime\":\"PT5M\",\"recipeYield\":2}]"
        let draft = try #require(WebRecipe.draft(from: [block], page: page))
        #expect(draft.stepLines == ["Toast it.", "Eat it."])
        #expect([draft.cookTime, draft.serves] == [5, 2])
    }

    @Test func leavesOutWhatIngredientsCost() throws {
        let block = #"{"@type":"Recipe","name":"Soup","recipeIngredient":["1 onion, diced ($0.45)","2 cups broth (warm) ($1.20**)"]}"#
        let draft = try #require(WebRecipe.draft(from: [block], page: page))
        #expect(draft.ingredientLines == ["1 onion, diced", "2 cups broth (warm)"])
    }

    @Test func pagesWithoutARecipeGiveNothing() {
        #expect(WebRecipe.draft(from: [], page: page) == nil)
        #expect(WebRecipe.draft(from: [#"{"@type":"Recipe","name":"Empty"}"#], page: page) == nil)
    }
}

struct RecipeLinkTests {
    @Test(arguments: [
        ("https://example.com/pie?x=1", "https://example.com/pie?x=1"), ("Try this! http://example.com/pie", "https://example.com/pie"),
        (" example.com/pie ", "https://example.com/pie"), ("apple pie", nil), ("pie", nil), ("https://localhost/a", nil), ("", nil),
    ] as [(String, String?)])
    func findsTheLink(text: String, expected: String?) { #expect(RecipeLink.url(in: text)?.absoluteString == expected) }
}

struct TextRecipeTests {
    @Test func sortsPastedTextWithHeadings() {
        let draft = TextRecipe.draft(from: """
        Grandma’s Rolls
        A Sunday staple.
        Prep time: 20 min | Cook time: 1 hr | Serves 12

        INGREDIENTS
        • 3 cups flour
        For the glaze:
        2 tbsp butter

        Directions:
        1. Mix everything.
        2. Bake 20 minutes at 350.
        Notes
        Doubles well.
        """)
        #expect(draft.title == "Grandma’s Rolls")
        #expect(draft.ingredientLines == ["3 cups flour", "For the glaze:", "2 tbsp butter"])
        #expect(draft.stepLines == ["Mix everything.", "Bake 20 minutes at 350."])
        #expect(draft.story == "A Sunday staple.\nDoubles well.")
        #expect([draft.prepTime, draft.cookTime, draft.serves] == [20, 60, 12])
    }

    @Test func joinsLinesThatWrappedInAPhoto() {
        let draft = TextRecipe.draft(from: """
        Apple Pie
        Ingredients
        6 cups apples, peeled
        and sliced
        1 cup sugar
        Directions
        Mix the apples with
        the sugar.
        Bake for 45 minutes
        until golden.
        """, isPhoto: true)
        #expect(draft.ingredientLines == ["6 cups apples, peeled and sliced", "1 cup sugar"])
        #expect(draft.stepLines == ["Mix the apples with the sugar.", "Bake for 45 minutes until golden."])
        #expect(draft.category == .dessert)
    }

    @Test func numbersKeepStepsTogether() {
        let draft = TextRecipe.draft(from: "Soup\nIngredients\nSalt\nMethod\n1\nBoil water.\nKeep it hot.\n2\nAdd salt.")
        #expect(draft.stepLines == ["Boil water. Keep it hot.", "Add salt."])
    }

    @Test func sortsACardWithoutHeadings() {
        let draft = TextRecipe.draft(from: "Fudge\n2 cups sugar\n½ cup milk\nvanilla\nBoil the sugar and milk together.\nBake 20 minutes.")
        #expect(draft.title == "Fudge")
        #expect(draft.ingredientLines == ["2 cups sugar", "½ cup milk", "vanilla"])
        #expect(draft.stepLines == ["Boil the sugar and milk together.", "Bake 20 minutes."])
    }

    @Test func emptyTextGivesAnEmptyDraft() { #expect(TextRecipe.draft(from: " \n ").isEmpty) }
}

struct RecipeDraftTests {
    @Test func saysWhatIsMissing() {
        var draft = RecipeDraft()
        #expect(draft.problem(for: .phone) != nil)
        draft.title = "Soup"
        draft.ingredients = "Water"
        #expect(draft.problem(for: .phone) == nil)
        #expect(draft.problem(for: .family) == "Add at least one step.")
        draft.steps = "Boil"
        #expect(draft.problem(for: .family) == "Add a line about where the recipe came from.")
        draft.story = "Mom"
        #expect(draft.problem(for: .family) == nil)
        draft.cookTime = 4321
        #expect(draft.problem(for: .phone) != nil)
    }

    @Test func cleansLinesLikeTheSite() {
        #expect(RecipeDraft.clean("• 2 eggs\n---\n\n▢ - 1 cup  milk", isStep: false) == ["2 eggs", "1 cup milk"])
        #expect(RecipeDraft.clean("Step 1: Mix\n2) Bake", isStep: true) == ["Mix", "Bake"])
        #expect(RecipeDraft.clean("1. Mix", isStep: false) == ["1. Mix"])
    }

    @Test func mixedAmountsWithAndCanBeScaled() {
        let lines = RecipeDraft.clean("2 and 1/4 cups oats\n1 and ½ tsp salt\n1 and 2 more eggs", isStep: false)
        #expect(lines == ["2 1/4 cups oats", "1 ½ tsp salt", "1 and 2 more eggs"])
        #expect(IngredientScaler.scale(lines[0], by: 2).text == "4½ cups oats")
    }

    @MainActor
    @Test func phoneOnlyRecipesCanBeKeptEditedAndReopened() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString)")
        let saved = SavedRecipes(folder: folder) { _ in nil }
        var draft = RecipeDraft()
        draft.title = "Soup"
        draft.ingredients = "Water"
        let first = try saved.keep(draft)
        let second = try saved.keep(draft)
        #expect(first.isOnlyOnPhone && second.isOnlyOnPhone && first.id != second.id)

        draft = RecipeDraft(first)
        draft.title = "Better soup"
        #expect(try saved.keep(draft, replacing: first).id == first.id)
        let reopened = SavedRecipes(folder: folder) { _ in nil }
        #expect(Set(reopened.recipes.map(\.title)) == ["Soup", "Better soup"])
    }
}

@MainActor
struct SharedInboxTests {
    @Test func sharedRecipesMoveIntoSavedOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)")
        let inbox = SharedInbox(folder: folder.appendingPathComponent("inbox"))
        let saved = SavedRecipes(folder: folder.appendingPathComponent("saved")) { _ in nil }
        saved.collect(from: inbox)
        #expect(saved.recipes.isEmpty)

        var draft = RecipeDraft()
        draft.title = "Soup"
        draft.ingredients = "• Water\nSalt"
        draft.serves = 4
        try inbox.add(draft)
        draft.title = "Bread"
        try inbox.add(draft)
        saved.collect(from: inbox)
        saved.collect(from: inbox)

        #expect(saved.recipes.map(\.title) == ["Bread", "Soup"])
        #expect(saved.recipes.allSatisfy { $0.isOnlyOnPhone })
        #expect(saved.recipes[0].ingredients == ["Water", "Salt"])
        #expect(saved.recipes[0].serves == 4)
        #expect(inbox.recipes().isEmpty)
    }
}

struct SubmitTests {
    private var draft: RecipeDraft {
        var draft = RecipeDraft()
        draft.title = " Soup "
        draft.story = "Mom’s"
        draft.ingredients = "• Water"
        draft.steps = "1. Boil"
        draft.serves = 4
        return draft
    }

    private func api(status: Int, body: String) -> RecipeAPI {
        RecipeAPI(fetch: { request in
            #expect(request.httpMethod == "POST")
            #expect(request.url?.absoluteString == "https://thewaitfamily.com/api/recipes")
            let sent = try #require(try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
            #expect(sent["title"] as? String == "Soup")
            #expect(sent["ingredients"] as? [String] == ["Water"])
            #expect(sent["steps"] as? [String] == ["Boil"])
            #expect(sent["submittedBy"] as? String == "Test Cook")
            #expect(sent["serves"] as? Int == 4)
            #expect(sent["prepTime"] == nil)
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
    }

    @Test func sendsWhatTheSiteExpects() async throws {
        try await api(status: 201, body: #"{"status":"pending"}"#).submit(draft, from: "Test Cook ")
    }

    @Test func showsTheSitesReasonButNotServerErrors() async {
        await #expect(throws: RecipeAPI.SubmitFailure(errorDescription: "Invalid category")) {
            try await api(status: 400, body: #"{"message":"Invalid category"}"#).submit(draft, from: "Test Cook")
        }
        await #expect(throws: RecipeAPI.SubmitFailure(errorDescription: "The recipe couldn’t be sent. Please try again later.")) {
            try await api(status: 500, body: #"{"message":"SQL error"}"#).submit(draft, from: "Test Cook")
        }
    }
}

struct RecipeFilesTests {
    @Test func readsAMelaRecipe() throws {
        let json = ##"{"id":"a","title":"Stew","text":"Cozy","ingredients":"# Broth\n2 cups stock","instructions":"Simmer.\nServe.","link":"https://www.example.com/x","prepTime":"10 min","cookTime":"1 hr","yield":"4 servings","categories":["Dinner"],"images":["AAAA"]}"##
        let draft = try #require(RecipeFiles.drafts(in: Data(json.utf8)).first)
        #expect(draft.ingredientLines == ["Broth:", "2 cups stock"])
        #expect(draft.stepLines == ["Simmer.", "Serve."])
        #expect(draft.story == "Cozy\n\nFrom example.com")
        #expect([draft.prepTime, draft.cookTime, draft.serves] == [10, 60, 4])
    }

    @Test func refusesOtherAndDamagedFiles() {
        for data in [Data(), Data("hello".utf8), Data([0x50, 0x4B, 0x03, 0x04]), Data(#"{"title":""}"#.utf8), Data([0x1F, 0x8B, 8])] {
            #expect(throws: RecipeFiles.Failure.self) { try RecipeFiles.drafts(in: data) }
        }
    }

    #if canImport(Compression)
    /// Made with Python's zipfile and gzip: a compressed Paprika export of "Test Soup" and "Test Bread".
    @Test func readsAPaprikaExport() throws {
        let data = try #require(Data(base64Encoded: paprikaExport))
        let drafts = try RecipeFiles.drafts(in: data)
        #expect(drafts.map(\.title) == ["Test Soup", "Test Bread"])
        #expect(drafts[0].ingredientLines == ["2 cups water", "Salt"])
        #expect(drafts[0].stepLines == ["Boil.", "Serve."])
        #expect(drafts[0].story == "Family favorite\n\nFrom Test Cook")
        #expect([drafts[0].prepTime, drafts[0].cookTime, drafts[0].serves] == [5, 20, 4])
        #expect(throws: RecipeFiles.Failure.self) { try RecipeFiles.drafts(in: data.prefix(data.count - 30)) }
    }
    #endif
}

private let paprikaExport =
    "UEsDBBQAAAAIAAAAIQB1ZcXv5QAAAOAAAAAXAAAAVGVzdCBTb3VwLnBhcHJpa2FyZWNpcGUB4AAf/x+LCAAAAAAAAv9Fj0FOAzEMRa8SZY2qqo" +
    "INS4q4QNnRahRlTLHI2JHjtCDE3WsH0S79/ov98xM7zvExxK94FyKlBXx4haZhx706RDoKzAikzbNNyL22cE4KsqddKurSjAJZkWk4T4xltSeL" +
    "QU6wGgK0LFhdceMlLVi+w3s6saDCOM4K47UPjbvkW5ct8+cNT13Kv1gF6qT41/shLEhOs/lXulk7bs6VNZVrMDZaQ/vhODzatnA/Ntj/jtZtVH" +
    "qLz0gEEg9+8YOVpzlpsoR6KcYkqS2xef17AQs7D0pSAQAAUEsDBBQAAAAIAAAAIQDyY/S45QAAAOAAAAAYAAAAVGVzdCBCcmVhZC5wYXByaWth" +
    "cmVjaXBlAeAAH/8fiwgAAAAAAAL/RY9BTgMxDEWvEmWNqqqCDcuCuADsKBpZGVMsMvbIcQoIcXfsINql33+xf75zpznfpvyZr1JmWDCGJ2yW9o" +
    "owByU+Ks6EbC3CXSp9bekDDPXAj1AtpJkUi5HwcPZCdXNgj1FPuBkCtqK0hhLGAyxUv9IrnETJcFwXw/E6hiZdy6XMncj7BU9d67+4Kq6T0V/x" +
    "m7QQBy3un+luG7gFNzGo52Bs9Ib+w3F4tG3pemzw/x2926j0nO+JGTW/xMU3MZlmMPCEe63OFMyX+Lz9+QVfHgKBUwEAAFBLAQIUAxQAAAAIAA" +
    "AAIQB1ZcXv5QAAAOAAAAAXAAAAAAAAAAAAAACAAQAAAABUZXN0IFNvdXAucGFwcmlrYXJlY2lwZVBLAQIUAxQAAAAIAAAAIQDyY/S45QAAAOAA" +
    "AAAYAAAAAAAAAAAAAACAARoBAABUZXN0IEJyZWFkLnBhcHJpa2FyZWNpcGVQSwUGAAAAAAIAAgCLAAAANQIAAAAA"
