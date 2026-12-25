import Foundation

/// Reads times, servings and categories the way recipe sites and other apps write them.
enum RecipeFields {
    /// "PT1H30M", "1 hr 30 min", "1:30", "1 ½ hours", "45", or nil when there is no time in it.
    static func minutes(_ text: String) -> Int? {
        let text = text.trimmed.lowercased()
        let total: Double
        if text.hasPrefix("p") {
            total = sum(of: text, units: [("d", 1440), ("h", 60), ("m", 1)], pattern: { #"([0-9.]+)"# + $0 })
        } else if let plain = Double(text) {
            total = plain
        } else if let clock = text.wholeMatch(of: /(\d{1,2}):(\d{2})/) {
            total = (Double(clock.1) ?? 0) * 60 + (Double(clock.2) ?? 0)
        } else {
            let text = fractions.reduce(text) { $0.replacingOccurrences(of: #"\s*"# + $1.key, with: $1.value, options: .regularExpression) }
            total = sum(of: text, units: [("d(?:ays?)?", 1440), ("h(?:ours?|rs?)?", 60), ("m(?:in(?:ute)?s?)?", 1)]) {
                #"([0-9]*\.?[0-9]+)\s*(?:(?:-|–|to)\s*[0-9.]+\s*)?"# + $0 + #"\b"#
            }
        }
        guard total >= 1, total <= Double(RecipeDraft.maxMinutes) else { return nil }
        return Int(total.rounded())
    }

    private static let fractions = ["½": ".5", "¼": ".25", "¾": ".75"]

    private static func sum(of text: String, units: [(String, Double)], pattern: (String) -> String) -> Double {
        units.reduce(0) { total, unit in
            guard let amount = text.firstGroup(of: pattern(unit.0)).flatMap(Double.init) else { return total }
            return total + amount * unit.1
        }
    }

    /// "4", "Serves 4-6" or "4 servings". A yield like "24 cookies" isn't a number of servings.
    static func servings(_ text: String) -> Int? {
        let text = text.trimmed.lowercased()
        let isCount = Int(text) != nil || text.wholeMatch(of: /\d+\s*(?:-|–|to)\s*\d+/) != nil
        guard isCount || text.contains(/serv|people|person|portion/) else { return nil }
        return text.firstGroup(of: "([0-9]+)").flatMap { Int($0) }.positive.flatMap { $0 <= 500 ? $0 : nil }
    }

    /// The first of the site's categories named in the text.
    static func category(_ text: String) -> RecipeCategory? {
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        return categoryWords.first { !words.isDisjoint(with: $0.1) }?.0
    }

    // In order of how much each one says: "Side Dish, Dinner" is a side, and "Dinner, Salad" is a salad.
    private static let categoryWords: [(RecipeCategory, Set<String>)] = [
        (.dessert, ["dessert", "desserts", "cake", "cakes", "cookies", "pie", "candy"]),
        (.breakfast, ["breakfast", "brunch"]),
        (.beverage, ["beverage", "beverages", "drink", "drinks", "smoothie", "smoothies", "cocktail", "cocktails"]),
        (.appetizer, ["appetizer", "appetizers", "starter", "starters"]),
        (.salad, ["salad", "salads"]),
        (.side, ["side", "sides"]),
        (.snack, ["snack", "snacks"]),
        (.lunch, ["lunch"]),
        (.dinner, ["dinner", "entree", "main", "mains", "supper"]),
    ]

    /// "seriouseats.com" from any link on that site.
    static func siteName(_ url: URL?) -> String? {
        guard let host = url?.host?.lowercased() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

extension String {
    /// The first captured group of the first match.
    func firstGroup(of pattern: String) -> String? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = expression.firstMatch(in: self, range: NSRange(startIndex..., in: self)),
              let range = Range(match.range(at: 1), in: self)
        else { return nil }
        return String(self[range])
    }
}
