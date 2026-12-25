import Foundation

struct RecipeFilter: Equatable, Sendable {
    enum MaxTime: Int, CaseIterable, Identifiable, Sendable {
        case halfHour = 30
        case hour = 60

        var id: Int { rawValue }
        var label: String { self == .halfHour ? "30 min or less" : "1 hour or less" }
    }

    var query = ""
    var category: RecipeCategory?
    var maxTime: MaxTime?

    var isActive: Bool { !Self.words(in: query).isEmpty || category != nil || maxTime != nil }

    func apply(to recipes: [Recipe]) -> [Recipe] {
        let words = Self.words(in: query)
        return recipes.filter { recipe in
            if let category, recipe.category != category.rawValue { return false }
            if let maxTime, !(1...maxTime.rawValue).contains(recipe.totalMinutes) { return false }
            return Self.matches(recipe, words: words)
        }
    }

    private static func matches(_ recipe: Recipe, words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let text = fold(
            ([recipe.title, recipe.description, recipe.submittedBy ?? ""] + recipe.ingredients).joined(separator: " ")
        )
        return words.allSatisfy(text.contains)
    }

    private static func words(in query: String) -> [String] {
        fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Ignores case, accents and curly apostrophes, so "jalapeno" finds "Jalapeño".
    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
    }
}
