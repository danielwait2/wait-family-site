import Foundation

/// A recipe being added, typed in or imported, before it is kept on the phone or sent to the family.
struct RecipeDraft: Hashable, Identifiable, Sendable {
    /// The longest prep or cook time the site accepts.
    static let maxMinutes = 3 * 24 * 60

    let id = UUID()
    var title = ""
    var story = ""
    /// One per line, the way they are edited.
    var ingredients = ""
    var steps = ""
    var category = RecipeCategory.dinner
    var prepTime: Int?
    var cookTime: Int?
    var serves: Int?

    static func == (one: RecipeDraft, other: RecipeDraft) -> Bool { one.contents == other.contents }

    func hash(into hasher: inout Hasher) { hasher.combine(contents) }

    var isEmpty: Bool { self == RecipeDraft() }

    var ingredientLines: [String] { Self.clean(ingredients, isStep: false) }
    var stepLines: [String] { Self.clean(steps, isStep: true) }

    enum Destination { case phone, family }

    /// What still has to be filled in, or nil when the recipe is ready. The site asks for more than the phone does.
    func problem(for destination: Destination) -> String? {
        if title.trimmed.isEmpty { return "Give the recipe a name." }
        if ingredientLines.isEmpty { return "Add at least one ingredient." }
        if [prepTime, cookTime].contains(where: { ($0 ?? 0) > Self.maxMinutes }) {
            return "Prep and cook time can be up to 3 days (4320 minutes) each."
        }
        guard destination == .family else { return nil }
        if stepLines.isEmpty { return "Add at least one step." }
        if story.trimmed.isEmpty { return "Add a line about where the recipe came from." }
        return nil
    }

    func recipe(id: Int) -> Recipe {
        Recipe(
            id: id, title: title.trimmed, description: story.trimmed, ingredients: ingredientLines, steps: stepLines,
            imageURL: nil, category: category.rawValue, submittedBy: nil, prepTime: prepTime.positive,
            cookTime: cookTime.positive, serves: serves.positive, timesMade: 0
        )
    }

    private var contents: [String] {
        [title, story, ingredients, steps, category.rawValue] + [prepTime, cookTime, serves].map { $0.map(String.init) ?? "" }
    }

    /// Drops bullets, step numbers and divider lines, matching server/src/lib/cleanRecipeLines.js.
    /// Also turns "2 and 1/4 cups" into "2 1/4 cups", because scaling would only change the 2.
    static func clean(_ text: String, isStep: Bool) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            var line = line
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmed
                .replacingOccurrences(of: #"^(?:[▢☐□•·*\-–—]+\s*)+"#, with: "", options: .regularExpression)
            if isStep {
                line = line.replacingOccurrences(
                    of: #"^(?:step\s*)?\d+\s*[.):]\s*"#, with: "", options: [.regularExpression, .caseInsensitive]
                )
            } else {
                line = line.replacingOccurrences(
                    of: #"^(\d+) and (?=\d+\s*[/⁄]\s*\d|[½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞])"#, with: "$1 ",
                    options: [.regularExpression, .caseInsensitive]
                )
            }
            line = line.trimmed
            return line.contains(where: { $0.isLetter || $0.isNumber }) ? line : nil
        }
    }
}

extension RecipeDraft {
    /// Opens a recipe kept only on the phone for editing.
    init(_ recipe: Recipe) {
        title = recipe.title
        story = recipe.description
        ingredients = recipe.ingredients.joined(separator: "\n")
        steps = recipe.steps.joined(separator: "\n")
        category = RecipeCategory(rawValue: recipe.category) ?? .other
        prepTime = recipe.prepTime
        cookTime = recipe.cookTime
        serves = recipe.serves
    }
}

extension Recipe {
    /// Recipes that exist only on this phone have negative ids, so they never match one on the site.
    var isOnlyOnPhone: Bool { id < 0 }
}

extension Optional where Wrapped == Int {
    /// Zero and below mean "not given".
    var positive: Int? { flatMap { $0 > 0 ? $0 : nil } }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
