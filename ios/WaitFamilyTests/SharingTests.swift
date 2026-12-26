import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import WaitFamily

private func recipe(serves: Int? = 4) throws -> Recipe {
    var fields: [String: Any] = [
        "id": 7, "title": "Mac & <b>Cheese</b>", "description": "", "submittedBy": "Test Cook", "prepTime": 10, "cookTime": 20,
        "ingredients": ["Sauce:", "1 cup milk"], "steps": ["Boil", "Bake"], "likes": 2,
    ]
    fields["serves"] = serves
    return try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: fields))
}

private func api(_ status: Int, _ body: String) -> RecipeAPI {
    RecipeAPI { request in
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

struct MadeThisTests {
    @Test func sendsTheNameAndNote() async throws {
        let api = RecipeAPI { request in
            #expect(request.httpMethod == "POST")
            #expect(request.url?.absoluteString == "https://thewaitfamily.com/api/recipes/7/made-this")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            let sent = try JSONDecoder().decode([String: String].self, from: #require(request.httpBody))
            #expect(sent == ["name": "Test", "note": "Good"])
            let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
            return (Data(#"{"likes":3,"notePending":true}"#.utf8), response)
        }
        #expect(try await api.recordMade(recipe: 7, name: "Test", note: "Good") == MadeThisResult(likes: 3, notePending: true))
    }

    @Test(arguments: [(404, RecipeAPI.Failure.recipeGone), (500, .notSent), (201, .notSent)])
    func reportsWhatWentWrong(status: Int, expected: RecipeAPI.Failure) async {
        await #expect(throws: expected) { try await api(status, "{}").recordMade(recipe: 7, name: "", note: "") }
    }

    @Test func reportsBeingOffline() async {
        let api = RecipeAPI { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: RecipeAPI.Failure.offline) { try await api.recordMade(recipe: 7, name: "", note: "") }
    }

    @Test func readsNotes() async throws {
        let body = #"{"id":7,"title":"Soup","madeThis":[{"id":1,"name":null,"note":"Yum","createdAt":"2026-12-01 02:00:00"},{"note":"No id"}]}"#
        let notes = try await api(200, body).notes(forRecipe: 7)
        #expect(notes.map(\.note) == ["Yum"])
        #expect(notes.first?.month(in: try #require(TimeZone(identifier: "UTC"))) == "December 2026")
        #expect(notes.first?.month(in: try #require(TimeZone(identifier: "America/Phoenix"))) == "November 2026")
        #expect(MadeThisNote(id: 1, name: nil, note: nil, createdAt: "soon").month() == nil)
    }

    @MainActor
    @Test func updatesTheCountEverywhere() async throws {
        let store = RecipeStore(api: RecipeAPI { request in
            let isPost = request.httpMethod == "POST"
            let body = isPost ? #"{"likes":3,"notePending":false}"# : #"[{"id":7,"title":"Soup","likes":2}]"#
            let response = HTTPURLResponse(url: request.url!, statusCode: isPost ? 201 : 200, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        })
        await store.refresh()
        _ = try await store.recordMade(try #require(store.recipes.first), name: "", note: "")
        #expect(store.recipes.map(\.timesMade) == [3])
    }
}

struct RecipePrintoutTests {
    @Test func printsScaledAmountsWithMatchingServings() throws {
        let recipe = try recipe()
        var scale = ServingScale(baseServings: recipe.serves)
        (0..<4).forEach { _ in scale.increase() }
        let html = RecipePrintout(recipe: recipe, scale: scale).html
        #expect(html.contains("2 cup milk"))
        #expect(html.contains("Prep 10 min · Cook 20 min · Makes 8 servings"))
        #expect(html.contains("<h3>Sauce</h3>"))
        #expect(html.contains("https://thewaitfamily.com/recipes/7"))
        #expect(!html.contains("<img"))
    }

    @Test func keepsHeadingsWithTheirFirstLine() throws {
        let html = RecipePrintout(recipe: try recipe(), scale: ServingScale(baseServings: 4)).html
        #expect(html.contains(#"<div class="keep"><h2>Ingredients</h2><h3>Sauce</h3><p class="line">1 cup milk</p></div>"#))
        #expect(html.contains(#"<div class="keep"><h2>Steps</h2><ol><li>Boil</li></ol></div><ol start="2"><li>Bake</li></ol>"#))
    }

    @Test func neverTreatsRecipeTextAsHTML() throws {
        let html = RecipePrintout(recipe: try recipe(), scale: ServingScale(baseServings: 4)).html
        #expect(html.contains("Mac &amp; &lt;b&gt;Cheese&lt;/b&gt;"))
    }

    @Test func mentionsBatchesOnlyWhenScaled() throws {
        let recipe = try recipe(serves: nil)
        var scale = ServingScale(baseServings: nil)
        #expect(!RecipePrintout(recipe: recipe, scale: scale).html.contains("Makes"))
        scale.increase()
        #expect(RecipePrintout(recipe: recipe, scale: scale).html.contains("Makes 1.5× batch"))
    }
}

struct SiteLinkTests {
    @Test func reportsSayWhatTheyAreAbout() {
        #expect(SiteLink.report(recipe: 12).absoluteString == "https://thewaitfamily.com/support?recipe=12")
        #expect(SiteLink.report(recipe: 12, note: 5).absoluteString == "https://thewaitfamily.com/support?recipe=12&note=5")
        #expect(SiteLink.report(story: 3).absoluteString == "https://thewaitfamily.com/support?story=3")
    }
}
