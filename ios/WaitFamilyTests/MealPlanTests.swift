import Foundation
import Testing
@testable import WaitFamily

private func recipe(_ title: String = "Soup", id: Int = 1, serves: Int? = 4) throws -> Recipe {
    var fields: [String: Any] = ["id": id, "title": title, "ingredients": ["2 onions"], "steps": ["Boil"]]
    fields["serves"] = serves
    return try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: fields))
}

private func day(_ text: String) throws -> PlanDay {
    PlanDay(try Date("\(text)T12:00:00Z", strategy: .iso8601), in: .gmt)
}

struct PlanDayTests {
    @Test func aWeekCrossesTheNewYear() throws {
        let week = try day("2026-12-28").days(7)
        #expect(week.count == 7)
        #expect(try week.last == day("2027-01-03"))
        #expect(week == week.sorted())
    }

    @Test func addingDaysSkipsNothingWhenClocksChange() throws {
        #expect(try day("2027-03-13").days(3) == [day("2027-03-13"), day("2027-03-14"), day("2027-03-15")])
        #expect(try day("2027-03-01").adding(-1) == day("2027-02-28"))
    }

    @Test func theDayComesFromTheLocalTime() throws {
        let lateEvening = try Date("2026-12-27T03:00:00Z", strategy: .iso8601)
        let denver = try #require(TimeZone(identifier: "America/Denver"))
        #expect(try PlanDay(lateEvening, in: denver) == day("2026-12-26"))
        #expect(try PlanDay(lateEvening, in: .gmt) == day("2026-12-27"))
    }

    @Test func namesTheNearestDays() throws {
        let today = try day("2026-12-26")
        #expect(today.name(today: today) == "Today")
        #expect(today.adding(1).name(today: today) == "Tomorrow")
        #expect(![today.adding(2), today.adding(-1)].map { $0.name(today: today) }.contains { ["Today", "Tomorrow"].contains($0) })
    }
}

struct RebasedScaleTests {
    @Test func keepsTheServingsWhenTheRecipeChanges() {
        var scale = ServingScale(baseServings: 4)
        scale.increase()
        scale.increase()
        let rebased = scale.rebased(on: 3)
        #expect(rebased.servings == 6)
        #expect(rebased.factor == 2)
        #expect(scale.rebased(on: 4) == scale)
        #expect(scale.rebased(on: nil) == ServingScale(baseServings: nil))
    }
}

@MainActor
struct MealPlanTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("plan-\(UUID().uuidString)")
    private let monday: PlanDay

    init() throws { monday = try day("2026-12-28") }

    private func open() -> MealPlan { MealPlan(folder: folder) }

    @Test func thePlanSurvivesARelaunch() throws {
        let soup = try recipe()
        var scale = ServingScale(baseServings: 4)
        scale.increase()
        try open().add(soup, on: monday, scale: scale)

        let plan = open()
        let meal = try #require(plan.meals(on: monday).first)
        #expect(plan.recipe(for: meal) == soup)
        #expect(plan.scale(for: meal).servings == 5)
        #expect(plan.meals(on: monday.adding(1)).isEmpty)
    }

    @Test func movingAMealKeepsItsGroceriesButANewAmountNeedsMore() throws {
        let plan = open()
        try plan.add(try recipe(), on: monday)
        try plan.markGroceriesAdded(for: plan.meals)

        try plan.change(plan.meals[0], day: monday.adding(2), scale: plan.meals[0].scale)
        #expect(plan.meals(on: monday.adding(2)).first?.hasGroceries == true)
        var bigger = plan.meals[0].scale
        bigger.increase()
        try plan.change(plan.meals[0], day: monday.adding(2), scale: bigger)
        #expect(open().meals.first?.hasGroceries == false)
    }

    @Test func cookingARecipeTwiceGivesTwoPortions() throws {
        let plan = open()
        let soup = try recipe()
        var double = ServingScale(baseServings: 4)
        for _ in 0..<4 { double.increase() }
        try plan.add(soup, on: monday)
        try plan.add(soup, on: monday.adding(3), scale: double)
        #expect(plan.portions(for: plan.meals).map(\.factor) == [1, 2])
        #expect(plan.nextDay(for: soup, from: monday) == monday)
        #expect(plan.nextDay(for: soup, from: monday.adding(1)) == monday.adding(3))
        #expect(plan.nextDay(for: soup, from: monday.adding(4)) == nil)
    }

    @Test func aRecipeIsKeptUntilItsLastMealIsRemoved() throws {
        let plan = open()
        let soup = try recipe()
        try plan.add(soup, on: monday)
        try plan.add(soup, on: monday.adding(1))
        try plan.remove(plan.meals[0])
        #expect(open().meals.count == 1)
        try plan.remove(plan.meals[0])
        #expect(open().meals.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["meals.json"])
    }

    @Test func picksUpEditsToPlannedRecipesOnly() throws {
        let plan = open()
        try plan.add(try recipe(), on: monday)
        plan.update(from: [try recipe("Better soup", serves: 2), try recipe("Chili", id: 2)])

        let reopened = open()
        let meal = try #require(reopened.meals.first)
        #expect(reopened.recipe(for: meal)?.title == "Better soup")
        #expect(reopened.scale(for: meal).servings == 4)
        #expect(reopened.portions(for: [meal]).map(\.factor) == [2])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }
}
