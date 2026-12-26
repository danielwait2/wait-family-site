import Foundation

/// A recipe and how much of it to make. The grocery list takes any number of these.
struct RecipePortion: Hashable, Sendable {
    let recipe: Recipe
    var factor: Double = 1
}

/// One ingredient line that could go on the grocery list.
struct GroceryLine: Identifiable, Equatable, Sendable {
    struct ID: Hashable, Sendable {
        /// Position of the recipe, because the same recipe can be cooked twice in a week.
        let portion: Int
        let line: Int
    }

    let id: ID
    let recipeTitle: String
    let text: IngredientScaler.Line

    /// The line with its amount, and the recipe it is for.
    var note: String { "\(GroceryName.withoutBullet(text.text)) (\(recipeTitle))" }

    /// Section headings are left out.
    static func lines(for portions: [RecipePortion]) -> [GroceryLine] {
        portions.enumerated().flatMap { index, portion in
            portion.recipe.ingredients.enumerated().compactMap { line, text in
                let isBlank = text.allSatisfy(\.isWhitespace)
                guard !isBlank, !RecipeFormat.isIngredientHeading(text) else { return nil }
                return GroceryLine(
                    id: ID(portion: index, line: line), recipeTitle: portion.recipe.title,
                    text: IngredientScaler.scale(text, by: portion.factor)
                )
            }
        }
    }
}

/// What to buy, taken from an ingredient line: "2 cloves garlic, minced" is "Garlic".
/// Reminders picks the aisle from this, so the amount goes in the reminder's notes.
struct GroceryName: Equatable, Sendable {
    let name: String

    /// The same for "Onion", "onions" and "2 onions".
    var key: String {
        var words = name.lowercased().split(separator: " ").map(String.init)
        guard let last = words.popLast() else { return "" }
        return (words + [Self.singular(last)]).joined(separator: " ")
    }

    /// Water from the tap.
    var isWater: Bool {
        let words = name.lowercased().split(separator: " ").map(String.init)
        return words.last == "water" && words.dropLast().allSatisfy { Self.waterWords.contains($0) }
    }

    init(line: String) {
        let whole = Self.withoutBullet(line)
        var text = whole.replacing(/\([^)]*\)/, with: " ")
        let hasAmount = Self.dropAmount(from: &text)
        var isPacked = false
        if hasAmount || Self.looseUnits.contains(Self.firstWord(of: text)) {
            isPacked = Self.dropUnit(from: &text)
        }
        // "1 cup + 3 tablespoons flour"
        while hasAmount, let plus = text.prefixMatch(of: /\s*(?:\+|plus\s)\s*/) {
            text = String(text[plus.range.upperBound...])
            guard Self.dropAmount(from: &text) else { break }
            _ = Self.dropUnit(from: &text)
        }
        text = Self.beforeInstructions(text, hasAmount: hasAmount)

        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        // Diced tomatoes in a can are a different thing to buy than tomatoes.
        while !isPacked, words.count > 1, Self.cuts.contains(words[0].lowercased()) { words.removeFirst() }
        while words.count > 1, let last = words.last, Self.cuts.contains(last.lowercased()) { words.removeLast() }
        let found = words.joined(separator: " ").trimmingCharacters(in: Self.edges)
        let name = found.contains(where: \.isLetter) ? found : whole
        self.name = name.prefix(1).uppercased() + name.dropFirst()
    }

    static func withoutBullet(_ line: String) -> String {
        line.replacing(/^[\s\-–•*]+/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dropAmount(from text: inout String) -> Bool {
        text = text.trimmingCharacters(in: .whitespaces)
        guard let end = IngredientScaler.amountEnd(in: text) else { return false }
        text = String(text[end...])
        return true
    }

    /// Drops the size and unit, and says whether the unit is a package such as a can.
    private static func dropUnit(from text: inout String) -> Bool {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        while words.count > 1, sizes.contains(words[0].lowercased()) { words.removeFirst() }
        defer { text = words.joined(separator: " ") }
        guard words.count > 1 else { return false }
        let unit = plain(words[0])
        guard units.contains(unit) || packages.contains(unit) else { return false }
        words.removeFirst()
        if words.count > 1, words[0].lowercased() == "of" { words.removeFirst() }
        while words.count > 1, sizes.contains(words[0].lowercased()) { words.removeFirst() }
        return packages.contains(unit)
    }

    /// Cuts "garlic, minced" at the comma, but not "boneless, skinless chicken" or "feta, blueberries, strawberries".
    private static func beforeInstructions(_ text: String, hasAmount: Bool) -> String {
        var end = text.endIndex
        if let example = text.range(of: " such as ", options: .caseInsensitive) { end = example.lowerBound }
        if let taste = text[..<end].firstMatch(of: /(?i)\s+to taste\s*$/) { end = taste.range.lowerBound }
        let kept = text[..<end]
        for comma in kept.indices where kept[comma] == "," {
            let head = kept[..<comma].split(whereSeparator: { $0.isWhitespace || $0 == "," })
            guard !head.allSatisfy({ descriptions.contains($0.lowercased()) }) else { continue }
            let tail = String(kept[kept.index(after: comma)...])
            let next = firstWord(of: tail)
            // Without an amount in front, a number later on is probably a second ingredient on the same line.
            if hasAmount || next.isEmpty || (cuts.contains(next) && !tail.contains(where: \.isNumber)) { return String(kept[..<comma]) }
        }
        return String(kept)
    }

    private static func firstWord(of text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).first.map { plain(String($0)) } ?? ""
    }

    private static func plain(_ word: String) -> String { word.lowercased().trimmingCharacters(in: edges) }

    private static func singular(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 4 { return word.dropLast(3) + "y" }
        if word.hasSuffix("oes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
        return word
    }

    private static let edges = CharacterSet(charactersIn: " ,.;:-–()")
    private static let waterWords: Set = ["cold", "warm", "hot", "boiling", "ice", "lukewarm", "tap", "cool", "iced"]
    private static let sizes: Set = ["small", "medium", "large", "extra-large", "big", "tall", "heaping", "scant", "level"]
    private static let looseUnits: Set = ["pinch", "dash", "handful", "splash", "drizzle"]
    private static let units: Set = looseUnits.union([
        "c", "cup", "cups", "t", "tsp", "tsps", "teaspoon", "teaspoons", "tbsp", "tbsps", "tbs", "tablespoon", "tablespoons",
        "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "g", "gram", "grams", "kg", "ml", "l", "liter", "liters",
        "pint", "pints", "quart", "quarts", "qt", "gallon", "gallons", "clove", "cloves", "head", "heads", "bunch", "bunches",
        "stick", "sticks", "slice", "slices", "piece", "pieces", "sprig", "sprigs", "pinches", "dashes", "handfuls",
    ])
    private static let packages: Set = [
        "can", "cans", "jar", "jars", "pack", "packs", "package", "packages", "pkg", "box", "boxes", "bag", "bags",
        "bottle", "bottles", "container", "containers", "carton", "cartons", "tin", "tins", "tube", "tubes",
    ]
    private static let descriptions: Set = [
        "boneless", "skinless", "bone-in", "skin-on", "fresh", "ripe", "lean", "dry", "dried", "unsalted", "salted",
        "low-sodium", "raw", "frozen", "firm", "sweet", "cold", "warm",
    ]
    /// How to prepare something, rather than what to buy.
    private static let cuts: Set = [
        "chopped", "diced", "minced", "grated", "peeled", "cubed", "sliced", "melted", "softened", "divided", "drained",
        "rinsed", "sifted", "beaten", "optional", "freshly", "finely", "thinly", "roughly", "coarsely", "to", "for",
    ]
}

/// One thing to buy, with a line of notes for each recipe that needs it.
struct GroceryItem: Equatable, Sendable {
    let name: GroceryName
    var notes: [String]

    /// Puts lines that need the same thing together, in the order they first appear.
    static func items(from lines: [GroceryLine]) -> [GroceryItem] {
        lines.reduce(into: []) { items, line in
            let name = GroceryName(line: line.text.text)
            if let index = items.firstIndex(where: { $0.name.key == name.key }) {
                items[index].notes.append(line.note)
            } else {
                items.append(GroceryItem(name: name, notes: [line.note]))
            }
        }
    }
}

/// Fits new groceries into a list that may already have some of them.
struct GroceryMerge: Equatable, Sendable {
    struct Reminder: Equatable, Sendable {
        let id: String
        let title: String
        let notes: String?
    }

    struct Update: Equatable, Sendable {
        let id: String
        let notes: String
    }

    private(set) var new: [GroceryItem] = []
    private(set) var updates: [Update] = []
    /// Already on the list for the same recipes, in the same amounts.
    private(set) var unchanged = 0

    init(adding items: [GroceryItem], to reminders: [Reminder]) {
        let listed = Dictionary(
            reminders.map { (GroceryName(line: $0.title).key, $0) }, uniquingKeysWith: { first, _ in first }
        )
        for item in items {
            guard let reminder = listed[item.name.key] else {
                new.append(item)
                continue
            }
            var existing = (reminder.notes ?? "").components(separatedBy: "\n")
            var missing: [String] = []
            for note in item.notes {
                // Each listed line answers for one new line, so cooking a recipe twice still counts twice.
                if let match = existing.firstIndex(of: note) { existing.remove(at: match) } else { missing.append(note) }
            }
            if missing.isEmpty {
                unchanged += 1
            } else {
                let kept = reminder.notes.flatMap { $0.isEmpty ? nil : $0 }
                updates.append(Update(id: reminder.id, notes: ([kept].compactMap(\.self) + missing).joined(separator: "\n")))
            }
        }
    }

    /// Says what happened, such as "Added 6 items. 2 were already there, so we added the amounts to them."
    var summary: String {
        var sentences: [String] = []
        if !new.isEmpty { sentences.append("Added \(new.count) \(new.count == 1 ? "item" : "items").") }
        if !updates.isEmpty {
            sentences.append(updates.count == 1
                ? "1 was already there, so we added the amount to it."
                : "\(updates.count) were already there, so we added the amounts to them.")
        }
        if unchanged > 0 {
            sentences.append(new.isEmpty && updates.isEmpty
                ? "Everything was already on the list."
                : "\(unchanged) needed no change.")
        }
        return sentences.joined(separator: " ")
    }
}
