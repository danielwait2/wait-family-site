import Foundation

/// Pages on the family site that the app opens in the browser.
enum SiteLink {
    static let privacy = RecipeAPI.site.appendingPathComponent("privacy")
    static let contact = RecipeAPI.site.appendingPathComponent("support")

    /// The contact page, filled in to report a recipe, or one family note on it.
    static func report(recipe: Int, note: Int? = nil) -> URL {
        contact.appending(queryItems: [
            URLQueryItem(name: "recipe", value: "\(recipe)"),
            note.map { URLQueryItem(name: "note", value: "\($0)") },
        ].compactMap(\.self))
    }

    static func report(story: Int) -> URL {
        contact.appending(queryItems: [URLQueryItem(name: "story", value: "\(story)")])
    }
}
