import Foundation

/// What someone in the family wrote after making a recipe. The site only sends approved ones.
struct MadeThisNote: Decodable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String?
    let note: String?
    let createdAt: String?

    /// Longest name and note the site keeps.
    static let nameLimit = 60
    static let noteLimit = 600

    /// The month it was written, such as "December 2026". The site stores times in UTC, without saying so.
    func month(in timeZone: TimeZone = .current) -> String? {
        let reader = DateFormatter()
        reader.locale = Locale(identifier: "en_US_POSIX")
        reader.timeZone = TimeZone(identifier: "UTC")
        reader.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let createdAt, let date = reader.date(from: createdAt) else { return nil }
        let writer = DateFormatter()
        writer.locale = Locale(identifier: "en_US")
        writer.timeZone = timeZone
        writer.dateFormat = "MMMM yyyy"
        return writer.string(from: date)
    }
}

/// The site's answer to "I made this".
struct MadeThisResult: Decodable, Equatable, Sendable {
    let likes: Int
    /// True when a name or note was sent, which waits for approval before it shows.
    let notePending: Bool
}

extension RecipeAPI {
    /// Approved notes from people who made the recipe, newest first.
    func notes(forRecipe id: Int) async throws -> [MadeThisNote] {
        struct Details: Decodable { let madeThis: LenientList<MadeThisNote>? }
        let (data, status) = try await send(request("api/recipes/\(id)"))
        guard status == 200 else { throw Failure.server }
        return try JSONDecoder().decode(Details.self, from: data).madeThis?.elements ?? []
    }

    /// Adds one to the recipe's count right away. A name or note waits for approval on the site.
    func recordMade(recipe id: Int, name: String, note: String) async throws(Failure) -> MadeThisResult {
        do {
            var request = request("api/recipes/\(id)/made-this")
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["name": name, "note": note])
            let (data, status) = try await send(request)
            if status == 404 { throw Failure.recipeGone }
            guard status == 201 else { throw Failure.notSent }
            return try JSONDecoder().decode(MadeThisResult.self, from: data)
        } catch {
            throw error as? Failure ?? .notSent
        }
    }
}
