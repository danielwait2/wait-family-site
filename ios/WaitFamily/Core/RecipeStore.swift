import Foundation
import Observation

/// The shared list of recipes. Older results stay on screen while a refresh runs or fails.
@MainActor
@Observable
final class RecipeStore {
    private(set) var recipes: [Recipe] = []
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?

    private let api: RecipeAPI
    private var lastLoaded: Date?
    private var inFlight: Task<Void, Never>?

    init(api: RecipeAPI = RecipeAPI()) {
        self.api = api
    }

    var isLoading: Bool { !hasLoaded && errorMessage == nil }

    var isOffline: Bool { errorMessage != nil && errorMessage == RecipeAPI.Failure.offline.errorDescription }

    var recent: [Recipe] { Array(recipes.prefix(8)) }

    var favorites: [Recipe] {
        Array(recipes.filter { $0.timesMade > 0 }.sorted { $0.timesMade > $1.timesMade }.prefix(8))
    }

    /// Categories that have at least one recipe, with how many.
    var categories: [(category: RecipeCategory, count: Int)] {
        let counts = Dictionary(grouping: recipes, by: \.category).mapValues(\.count)
        return RecipeCategory.allCases.compactMap { category in
            counts[category.rawValue].map { (category, $0) }
        }
    }

    func refreshIfStale(after interval: TimeInterval = 5 * 60) async {
        if let lastLoaded, Date().timeIntervalSince(lastLoaded) < interval { return }
        await refresh()
    }

    /// Runs in its own task so leaving a screen mid-load doesn't cancel it for the others.
    func refresh() async {
        if let inFlight { return await inFlight.value }
        let task = Task { await load() }
        inFlight = task
        await task.value
        inFlight = nil
    }

    func retry() async {
        errorMessage = nil
        await refresh()
    }

    private func load() async {
        do {
            recipes = try await api.recipes()
            hasLoaded = true
            errorMessage = nil
            lastLoaded = Date()
        } catch {
            errorMessage = (error as? RecipeAPI.Failure ?? .server).errorDescription
        }
    }
}
