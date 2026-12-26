import Foundation
import Testing
@testable import WaitFamily

private func recipe(_ title: String, _ ingredients: [String], id: Int = 1) throws -> Recipe {
    let fields: [String: Any] = ["id": id, "title": title, "ingredients": ingredients, "steps": []]
    return try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: fields))
}

private func items(_ portions: RecipePortion...) -> [GroceryItem] {
    GroceryItem.items(from: GroceryLine.lines(for: portions))
}

struct GroceryNameTests {
    @Test(arguments: [
        ("2 cloves garlic, minced", "Garlic"),
        ("1 tablespoon finely minced garlic", "Garlic"),
        ("1½ cups mushrooms (optional)", "Mushrooms"),
        ("1(8-ounce) can whole water chestnuts, drained and diced", "Whole water chestnuts"),
        ("1 (14.5 oz) can diced tomatoes, drained", "Diced tomatoes"),
        ("-1 can Italian style diced tomatoes", "Italian style diced tomatoes"),
        ("-3 tall cans of Hunts meat spaghetti sauce", "Hunts meat spaghetti sauce"),
        ("1 – 2 teaspoons flaky sea salt, such as Maldon, or a smaller amount", "Flaky sea salt"),
        ("1.5 lbs. tomatoes, such as Roma", "Tomatoes"),
        ("1 cup + 3 tablespoons flour", "Flour"),
        ("500g flour", "Flour"),
        ("1 medium onion, diced", "Onion"),
        ("2 bell peppers chopped", "Bell peppers"),
        ("Pinch of salt", "Salt"),
        ("Salt and pepper, to taste", "Salt and pepper"),
        ("Salt, to taste 1 head lettuce", "Salt, to taste 1 head lettuce"),
        ("2 boneless, skinless chicken breasts, cubed", "Boneless, skinless chicken breasts"),
        ("feta, blueberries, strawberries, balsamic dressing", "Feta, blueberries, strawberries, balsamic dressing"),
        ("4 cloves", "Cloves"),
        ("2 Eggs", "Eggs"),
        ("Chocolate Chips :)", "Chocolate Chips"),
        ("optional", "Optional"),
        ("12", "12"),
    ])
    func findsWhatToBuy(line: String, name: String) {
        #expect(GroceryName(line: line).name == name)
    }

    @Test(arguments: [("onion", "2 Onions"), ("1 tomato", "Tomatoes"), ("cherry", "3 cups cherries")])
    func matchesOneAndMany(first: String, second: String) {
        #expect(GroceryName(line: first).key == GroceryName(line: second).key)
    }

    @Test func knowsTapWater() {
        #expect(GroceryName(line: "¼ cup cold water").isWater)
        #expect(!GroceryName(line: "1 cup coconut water").isWater)
        #expect(!GroceryName(line: "1 can water chestnuts").isWater)
    }
}

struct GroceryItemTests {
    @Test func skipsHeadingsAndKeepsScaledAmounts() throws {
        let soup = try recipe("Soup", ["For the broth:", "2 cups chicken broth", " ", "-1 onion"])
        let found = items(RecipePortion(recipe: soup, factor: 2))
        #expect(found.map(\.name.name) == ["Chicken broth", "Onion"])
        #expect(found[0].notes == ["4 cups chicken broth (Soup)"])
    }

    @Test func combinesTheSameThingAcrossRecipes() throws {
        let soup = try recipe("Soup", ["1 onion, diced", "1 tsp salt"])
        let chili = try recipe("Chili", ["2 onions"], id: 2)
        let found = items(RecipePortion(recipe: soup), RecipePortion(recipe: chili))
        #expect(found.map(\.name.name) == ["Onion", "Salt"])
        #expect(found[0].notes == ["1 onion, diced (Soup)", "2 onions (Chili)"])
    }
}

struct GroceryMergeTests {
    private func onions(_ title: String, count: Int = 1) throws -> [GroceryItem] {
        let recipe = try recipe(title, ["2 onions"])
        return GroceryItem.items(from: GroceryLine.lines(for: Array(repeating: RecipePortion(recipe: recipe), count: count)))
    }

    @Test func addsToAnEmptyList() throws {
        let merge = GroceryMerge(adding: try onions("Soup"), to: [])
        #expect(merge.new.count == 1)
        #expect(merge.summary == "Added 1 item.")
    }

    @Test func addsAmountsToSomethingAlreadyListed() throws {
        let typed = GroceryMerge.Reminder(id: "a", title: "onion", notes: nil)
        #expect(GroceryMerge(adding: try onions("Soup"), to: [typed]).updates == [.init(id: "a", notes: "2 onions (Soup)")])

        let noted = GroceryMerge.Reminder(id: "a", title: "Onions", notes: "Red ones")
        let merge = GroceryMerge(adding: try onions("Soup"), to: [noted])
        #expect(merge.updates == [.init(id: "a", notes: "Red ones\n2 onions (Soup)")])
        #expect(merge.new.isEmpty)
    }

    @Test func sendingTheSameRecipeAgainChangesNothing() throws {
        let listed = GroceryMerge.Reminder(id: "a", title: "Onions", notes: "2 onions (Soup)")
        let merge = GroceryMerge(adding: try onions("Soup"), to: [listed])
        #expect(merge.new.isEmpty && merge.updates.isEmpty)
        #expect(merge.summary == "Everything was already on the list.")
    }

    @Test func cookingARecipeTwiceCountsTwice() throws {
        let twice = try onions("Soup", count: 2)
        #expect(twice[0].notes.count == 2)
        let listed = GroceryMerge.Reminder(id: "a", title: "Onions", notes: "2 onions (Soup)")
        #expect(GroceryMerge(adding: twice, to: [listed]).updates.first?.notes == "2 onions (Soup)\n2 onions (Soup)")
    }
}
