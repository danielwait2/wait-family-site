import Foundation
import Observation

struct PlannedMeal: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let recipeID: Int
    fileprivate(set) var day: PlanDay
    fileprivate(set) var scale: ServingScale
    /// Set once its ingredients went to the grocery list, so they aren't bought twice.
    fileprivate(set) var hasGroceries = false
}

/// Which recipes to cook on which days. It keeps its own copy of each recipe, so the plan works without a connection.
@MainActor
@Observable
final class MealPlan {
    /// In the order they were added.
    private(set) var meals: [PlannedMeal] = []
    private var recipes: [Int: Recipe] = [:]
    private let folder: URL

    init(folder: URL) {
        self.folder = folder
        guard let data = try? Data(contentsOf: mealsFile),
              let planned = try? JSONDecoder().decode([PlannedMeal].self, from: data)
        else { return }
        for id in Set(planned.map(\.recipeID)) {
            recipes[id] = (try? Data(contentsOf: recipeFile(id))).flatMap { try? JSONDecoder().decode(Recipe.self, from: $0) }
        }
        meals = planned.filter { recipes[$0.recipeID] != nil }
    }

    func meals(on day: PlanDay) -> [PlannedMeal] { meals.filter { $0.day == day } }

    /// The next day this recipe is planned for, if there is one.
    func nextDay(for recipe: Recipe, from today: PlanDay = .today) -> PlanDay? {
        meals.filter { $0.recipeID == recipe.id && $0.day >= today }.map(\.day).min()
    }

    func recipe(for meal: PlannedMeal) -> Recipe? { recipes[meal.recipeID] }

    /// How much to make, which follows the recipe if its servings were edited on the site.
    func scale(for meal: PlannedMeal) -> ServingScale {
        meal.scale.rebased(on: recipes[meal.recipeID]?.serves)
    }

    func portions(for meals: [PlannedMeal]) -> [RecipePortion] {
        meals.compactMap { meal in
            recipe(for: meal).map { RecipePortion(recipe: $0, factor: scale(for: meal).factor) }
        }
    }

    func add(_ recipe: Recipe, on day: PlanDay, scale: ServingScale? = nil) throws {
        try keep(recipe)
        let scale = scale ?? ServingScale(baseServings: recipe.serves)
        try write(meals + [PlannedMeal(id: UUID(), recipeID: recipe.id, day: day, scale: scale)])
    }

    /// Making a different amount means going back to the grocery list.
    func change(_ meal: PlannedMeal, day: PlanDay, scale: ServingScale) throws {
        let isSameAmount = scale == self.scale(for: meal)
        try update([meal.id]) { meal in
            meal.day = day
            meal.scale = scale
            meal.hasGroceries = meal.hasGroceries && isSameAmount
        }
    }

    func markGroceriesAdded(for meals: [PlannedMeal]) throws {
        try update(Set(meals.map(\.id))) { $0.hasGroceries = true }
    }

    func remove(_ meal: PlannedMeal) throws {
        try write(meals.filter { $0.id != meal.id })
        guard !meals.contains(where: { $0.recipeID == meal.recipeID }) else { return }
        recipes[meal.recipeID] = nil
        try? FileManager.default.removeItem(at: recipeFile(meal.recipeID))
    }

    /// Picks up edits to planned recipes. One that was taken down stays in the plan.
    func update(from latest: [Recipe]) {
        for recipe in latest where recipes[recipe.id] != nil { try? keep(recipe) }
    }

    private func update(_ ids: Set<UUID>, _ change: (inout PlannedMeal) -> Void) throws {
        var updated = meals
        for index in updated.indices where ids.contains(updated[index].id) { change(&updated[index]) }
        try write(updated)
    }

    /// One file per recipe, because some have their photo inside and are large.
    private func keep(_ recipe: Recipe) throws {
        guard recipes[recipe.id] != recipe else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(recipe).write(to: recipeFile(recipe.id), options: .atomic)
        recipes[recipe.id] = recipe
    }

    private func write(_ updated: [PlannedMeal]) throws {
        try JSONEncoder().encode(updated).write(to: mealsFile, options: .atomic)
        meals = updated
    }

    private var mealsFile: URL { folder.appendingPathComponent("meals.json") }
    private func recipeFile(_ id: Int) -> URL { folder.appendingPathComponent("recipe\(id).json") }
}
