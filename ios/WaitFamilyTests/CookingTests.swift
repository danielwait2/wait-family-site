import Foundation
import Testing
@testable import WaitFamily

private func soup(
    id: Int = 1, title: String = "Soup", ingredients: [String] = ["Salt", "Water", "Salt"],
    steps: [String] = ["Boil", "Simmer", "Serve"], photo: String? = "https://thewaitfamily.com/a.jpg"
) throws -> Recipe {
    var fields: [String: Any] = ["id": id, "title": title, "ingredients": ingredients, "steps": steps, "serves": 4, "prepTime": 5]
    fields["imageUrl"] = photo
    return try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: fields))
}

private func emptyDefaults() -> UserDefaults {
    let name = "tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

struct StepTimersTests {
    @Test(arguments: [
        ("Bake for 30 minutes.", [1800], ["30 min"]),
        ("Cook 1-2 minutes; rest 10 mins", [60, 600], ["1 min", "10 min"]),
        ("Bake 20 to 25 minutes", [1200], ["20 min"]),
        ("Simmer 1.5 hours", [5400], ["1 hr 30 min"]),
        ("Roast 1 HOUR, then 15 more minutes", [3600, 900], ["1 hr", "15 min"]),
        ("Whisk 30 seconds", [30], ["30 sec"]),
        ("Boil 2.5 minutes", [150], ["2 min 30 sec"]),
        ("Boil 5 minutes, stir, boil 5 minutes", [300], ["5 min"]),
        ("Chill 48 hours", [], []),
        ("Heat to 350 and add 2 minced onions", [], []),
    ])
    func findsTimes(step: String, seconds: [Int], labels: [String]) {
        let found = StepTimers.durations(in: step)
        #expect(found.map(\.seconds) == seconds)
        #expect(found.map(\.label) == labels)
    }

    @Test func splittingKeepsEveryWord() {
        let parts = StepTimers.split("Stir about 1-2 minutes; season.")
        #expect(parts == [
            .text("Stir about "), .time("1-2 minutes", .init(seconds: 60, label: "1 min")), .text("; season."),
        ])
    }
}

@MainActor
struct SavedRecipesTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("saved-\(UUID().uuidString)")

    private func open(photo: Data? = Data("photo".utf8)) -> SavedRecipes {
        SavedRecipes(folder: folder) { _ in photo }
    }

    @Test func savedRecipesAndPhotosSurviveARelaunch() async throws {
        let recipe = try soup()
        let saved = open()
        try saved.save(recipe)
        await saved.downloadMissingPhotos()

        let reopened = open(photo: nil)
        #expect(reopened.recipes == [recipe])
        #expect(reopened.contains(recipe))
        let file = try #require(reopened.photoFile(for: recipe))
        #expect(try Data(contentsOf: file) == Data("photo".utf8))
    }

    @Test func savingWorksWhenThePhotoFailsAndRetriesLater() async throws {
        let recipe = try soup()
        let offline = open(photo: nil)
        try offline.save(recipe)
        await offline.downloadMissingPhotos()
        #expect(offline.contains(recipe))
        #expect(offline.photoFile(for: recipe) == nil)

        let online = open()
        await online.downloadMissingPhotos()
        #expect(online.photoFile(for: recipe) != nil)
    }

    @Test func removingDeletesTheRecipeAndPhoto() async throws {
        let recipe = try soup()
        let saved = open()
        try saved.save(recipe)
        await saved.downloadMissingPhotos()
        try saved.remove(recipe)
        #expect(saved.recipes.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func picksUpEditsAndKeepsRecipesTakenDown() async throws {
        let saved = open()
        try saved.save(try soup(id: 1))
        try saved.save(try soup(id: 2))
        await saved.downloadMissingPhotos()

        let edited = try soup(id: 1, title: "Better soup", photo: "https://thewaitfamily.com/b.jpg")
        saved.update(from: [edited, try soup(id: 3)])
        #expect(Set(saved.recipes.map(\.title)) == ["Better soup", "Soup"])
        #expect(saved.photoFile(for: edited) == nil)
        await saved.downloadMissingPhotos()
        #expect(saved.photoFile(for: edited) != nil)
    }
}

@MainActor
struct CookProgressTests {
    @Test func remembersChecksAndTellsRepeatedLinesApart() throws {
        let defaults = emptyDefaults()
        let recipe = try soup()
        CookProgress(defaults: defaults).toggle(0, in: .ingredients, of: recipe)

        let progress = CookProgress(defaults: defaults)
        #expect(progress.isChecked(0, in: .ingredients, of: recipe))
        #expect(!progress.isChecked(2, in: .ingredients, of: recipe))
        #expect(!progress.isChecked(0, in: .steps, of: recipe))
        progress.clear(recipe)
        #expect(!CookProgress(defaults: defaults).hasChecks(in: recipe))
    }

    @Test func aCheckDoesNotMoveToADifferentLineAfterAnEdit() throws {
        let progress = CookProgress(defaults: emptyDefaults())
        progress.toggle(0, in: .ingredients, of: try soup())
        let edited = try soup(ingredients: ["Pepper", "Salt"])
        #expect(!progress.isChecked(0, in: .ingredients, of: edited))
        #expect(!progress.hasChecks(in: edited))
    }

    @Test func cookingPicksUpAtTheFirstUncheckedStep() throws {
        let progress = CookProgress(defaults: emptyDefaults())
        let recipe = try soup()
        #expect(progress.nextStep(in: recipe) == 0)
        progress.setChecked(true, 0, in: .steps, of: recipe)
        #expect(progress.nextStep(in: recipe) == 1)
        recipe.steps.indices.forEach { progress.setChecked(true, $0, in: .steps, of: recipe) }
        #expect(progress.nextStep(in: recipe) == 0)
    }
}

@MainActor
private final class FakeAlarms: TimerAlarms {
    var isAllowed = true
    var scheduleFails = false
    var active: Set<UUID>? = []

    func authorize() async -> Bool { isAllowed }
    func schedule(_ timer: CookTimer) async throws {
        if scheduleFails { throw CancellationError() }
        active?.insert(timer.id)
    }
    func dismiss(_ id: UUID) { active?.remove(id) }
    func activeIDs() -> Set<UUID>? { active }
    func changes() -> AsyncStream<Void> {
        AsyncStream { $0.yield(); $0.finish() }
    }
}

@MainActor
struct KitchenTimersTests {
    private let halfHour = StepTimers.Duration(seconds: 1800, label: "30 min")
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func startsAndCancels() async throws {
        let alarms = FakeAlarms()
        let timers = KitchenTimers(alarms: alarms, defaults: emptyDefaults(), now: { start })
        try await timers.start(halfHour, for: "Bread")
        let timer = try #require(timers.timers.first)
        #expect(timer.endsAt == start.addingTimeInterval(1800))
        #expect(alarms.active == [timer.id])
        timers.dismiss(timer)
        #expect(timers.timers.isEmpty)
        #expect(alarms.active == [])
    }

    @Test func neverShowsATimerThatCannotRing() async {
        let alarms = FakeAlarms()
        let timers = KitchenTimers(alarms: alarms, defaults: emptyDefaults())
        alarms.isAllowed = false
        await #expect(throws: KitchenTimers.Problem.notAllowed) { try await timers.start(halfHour, for: "Bread") }
        alarms.isAllowed = true
        alarms.scheduleFails = true
        await #expect(throws: KitchenTimers.Problem.failed) { try await timers.start(halfHour, for: "Bread") }
        #expect(timers.timers.isEmpty)
    }

    @Test func followsAlarmsStoppedFromTheLockScreen() async throws {
        let alarms = FakeAlarms()
        let defaults = emptyDefaults()
        let timers = KitchenTimers(alarms: alarms, defaults: defaults)
        try await timers.start(halfHour, for: "Bread")
        try await timers.start(halfHour, for: "Soup")
        let bread = try #require(timers.timers.first)

        alarms.active?.remove(bread.id)
        await timers.followAlarms()
        #expect(timers.timers.map(\.recipeTitle) == ["Soup"])
        #expect(KitchenTimers(alarms: alarms, defaults: defaults).timers.map(\.recipeTitle) == ["Soup"])

        alarms.active = nil
        await timers.followAlarms()
        #expect(timers.timers.count == 1)
    }

    @Test func repeatStartsTheSameCountdownAgain() async throws {
        var now = start
        let timers = KitchenTimers(alarms: FakeAlarms(), defaults: emptyDefaults(), now: { now })
        try await timers.start(halfHour, for: "Bread")
        now = start.addingTimeInterval(1810)
        let timer = try #require(timers.timers.first)
        #expect(timer.isDone(at: now))
        timers.restart(timer.id)
        #expect(timers.timers.first?.endsAt == now.addingTimeInterval(1800))
    }

    @Test(arguments: [(1800.0, "30:00"), (41.2, "0:42"), (3900, "1:05:00"), (-3, "0:00")])
    func countdown(left: Double, expected: String) {
        let timer = CookTimer(id: UUID(), recipeTitle: "", label: "", seconds: 1, endsAt: start.addingTimeInterval(left))
        #expect(timer.countdown(at: start) == expected)
    }
}
