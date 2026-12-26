import Foundation

struct RecipeAPI: Sendable {
    enum Failure: LocalizedError, Equatable {
        case offline
        case server
        case notSent
        case recipeGone

        var errorDescription: String? {
            switch self {
            case .offline: "You're offline. Connect to the internet and try again."
            case .server: "Couldn't reach the family site. Please try again."
            case .notSent: "Couldn't send that. Please try again."
            case .recipeGone: "This recipe is no longer on the family site."
            }
        }
    }

    static let site = URL(string: "https://thewaitfamily.com")!

    var baseURL = Self.site
    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    /// On the site but left out of the app until the family finishes them or puts them in its own words.
    static let heldBack: Set<Int> = [2, 20, 21, 26, 32, 33, 42]

    func recipes() async throws -> [Recipe] {
        let (data, status) = try await send(request("api/recipes"))
        guard status == 200 else { throw Failure.server }
        do {
            return try JSONDecoder().decode(LenientList<Recipe>.self, from: data).elements.filter { !Self.heldBack.contains($0.id) }
        } catch {
            throw Failure.server
        }
    }

    func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadRevalidatingCacheData
        request.timeoutInterval = 20
        return request
    }

    /// Returns the body and HTTP status, or throws `Failure.offline` when there's no connection.
    func send(_ request: URLRequest) async throws -> (Data, Int?) {
        do {
            let (data, response) = try await fetch(request)
            return (data, (response as? HTTPURLResponse)?.statusCode)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw Failure.offline
        }
    }
}
