import Foundation

struct RecipeAPI: Sendable {
    enum Failure: LocalizedError, Equatable {
        case offline
        case server

        var errorDescription: String? {
            switch self {
            case .offline: "You're offline. Connect to the internet and try again."
            case .server: "Couldn't load the recipes. Please try again."
            }
        }
    }

    var baseURL = URL(string: "https://thewaitfamily.com")!
    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    func recipes() async throws -> [Recipe] {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/recipes"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadRevalidatingCacheData
        request.timeoutInterval = 20

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await fetch(request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw Failure.offline
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.server }
        do {
            return try JSONDecoder().decode(LenientList<Recipe>.self, from: data).elements
        } catch {
            throw Failure.server
        }
    }
}
