import Foundation
import Observation

/// A list from the family site. Older results stay on screen while a refresh runs or fails.
@MainActor
@Observable
final class RemoteList<Element: Sendable> {
    private(set) var items: [Element] = []
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?

    private let fetch: @Sendable () async throws -> [Element]
    private var lastLoaded: Date?
    private var inFlight: Task<Void, Never>?

    init(fetch: @escaping @Sendable () async throws -> [Element]) {
        self.fetch = fetch
    }

    func refreshIfStale(after interval: TimeInterval = 5 * 60) async {
        if let lastLoaded, Date().timeIntervalSince(lastLoaded) < interval { return }
        await refresh()
    }

    /// Runs in its own task so leaving the screen mid-load doesn't cancel it.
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
            items = try await fetch()
            hasLoaded = true
            errorMessage = nil
            lastLoaded = Date()
        } catch {
            errorMessage = (error as? RecipeAPI.Failure ?? .server).errorDescription
        }
    }
}
