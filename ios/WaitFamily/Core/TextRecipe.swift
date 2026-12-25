import Foundation

/// Sorts a recipe written as plain text, pasted or read from a photo, into a name, ingredients and steps.
/// It guesses, so the result always goes to the form for a person to check.
enum TextRecipe {
    private enum Section { case intro, ingredients, steps, notes }

    /// `isPhoto` joins lines that only broke because the card or page ran out of width.
    static func draft(from text: String, isPhoto: Bool = false) -> RecipeDraft {
        var draft = RecipeDraft()
        var intro: [String] = [], ingredients: [String] = [], steps: [String] = [], notes: [String] = []
        let lines = text.split(whereSeparator: \.isNewline)
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
        let hasHeadings = lines.contains { [.ingredients, .steps].contains(heading($0)) }
        var section = Section.intro

        for line in lines {
            if let next = heading(line) {
                section = next
                continue
            }
            if readFacts(line, into: &draft) { continue }
            if draft.title.isEmpty, section == .intro {
                draft.title = line
                continue
            }
            switch hasHeadings ? section : guess(line, after: section) {
            case .intro: intro.append(line)
            case .ingredients:
                section = .ingredients
                ingredients.append(line)
            case .steps:
                section = .steps
                steps.append(line)
            case .notes: notes.append(line)
            }
        }

        draft.ingredients = (isPhoto ? joinIngredients(ingredients) : ingredients).joined(separator: "\n")
        draft.steps = joinSteps(steps, isPhoto: isPhoto).joined(separator: "\n")
        draft.story = (intro + notes).joined(separator: isPhoto ? " " : "\n")
        draft.category = RecipeFields.category(draft.title) ?? .dinner
        return draft
    }

    private static func heading(_ line: String) -> Section? {
        let words = line.lowercased().filter { $0.isLetter || $0.isWhitespace }.trimmed
        switch words {
        case "ingredients", "ingredient", "ingredient list", "what you need", "what youll need", "you will need": return .ingredients
        case "directions", "direction", "instructions", "instruction", "method", "steps", "preparation", "procedure",
             "how to make it", "what to do": return .steps
        case "notes", "note", "recipe notes", "tips", "cooks notes": return .notes
        default: return nil
        }
    }

    /// Without headings, a line that starts with an amount is an ingredient until the first full sentence.
    private static func guess(_ line: String, after section: Section) -> Section {
        if section == .steps || line.contains(/^(?i:step\s*)?\d+\s*[.):]\s/) { return .steps }
        let isShort = line.count <= 80
        if isShort, line.contains(/^[▢☐□•·*\-–—]*\s*[\d½⅓⅔¼¾⅛⅜⅝⅞]/) { return .ingredients }
        if section == .ingredients, isShort, !line.hasSuffix(".") { return .ingredients }
        return section == .ingredients ? .steps : .intro
    }

    /// Picks up lines like "Prep time: 15 min | Serves 4" and says whether the line held nothing else.
    private static func readFacts(_ line: String, into draft: inout RecipeDraft) -> Bool {
        guard line.count <= 90, line.contains(/^(?i:prep|cook|bak|total|serves|servings|yield|makes)/) else { return false }
        let prep = line.firstGroup(of: #"\bprep(?:aration)?(?:\s*time)?\s*:?\s*([^|,;]*?\d[^|,;]*?)(?=\s*(?:[|,;]|cook|bak|total|serv|yield|$))"#)
        let cook = line.firstGroup(of: #"\b(?:cook|bak)(?:ing|e)?(?:\s*time)?\s*:?\s*([^|,;]*?\d[^|,;]*?)(?=\s*(?:[|,;]|prep|total|serv|yield|$))"#)
        let servings = line.firstGroup(of: #"\b(?:serves|servings|yields?|makes)\s*:?\s*(\d.*)$"#)
        // "Bake 20 minutes at 350." is a step, while "Bake time: 20 minutes" is a fact.
        let isLabeled = line.contains(/(?i)time|:|^prep\s+\d|^cook\s+\d+\s*(?:m|h)\w*$|^(?:serves|servings|yield|makes)/)
        guard isLabeled, prep != nil || cook != nil || servings != nil || line.contains(/^(?i)total/) else { return false }
        draft.prepTime = prep.flatMap(RecipeFields.minutes) ?? draft.prepTime
        draft.cookTime = cook.flatMap(RecipeFields.minutes) ?? draft.cookTime
        if let servings {
            let isServes = line.contains(/(?i)serv/)
            draft.serves = RecipeFields.servings(isServes ? "serves \(servings)" : servings) ?? draft.serves
        }
        return true
    }

    private static func joinIngredients(_ lines: [String]) -> [String] {
        lines.reduce(into: []) { joined, line in
            if let last = joined.last, !last.hasSuffix(":"), line.first?.isLowercase == true {
                joined[joined.count - 1] = "\(last) \(line)"
            } else {
                joined.append(line)
            }
        }
    }

    private static func joinSteps(_ lines: [String], isPhoto: Bool) -> [String] {
        let startsNumbered = { (line: String) in line.contains(/^(?i:step\s*)?\d{1,2}\s*[.):](?:\s|$)|^(?i:step\s*)?\d{1,2}$/) }
        let isNumbered = lines.filter(startsNumbered).count >= 2
        return lines.reduce(into: []) { joined, line in
            let continues: Bool
            if isNumbered {
                continues = !startsNumbered(line)
            } else {
                continues = isPhoto && joined.last?.last.map { !".!?:".contains($0) } == true
            }
            if continues, let last = joined.last {
                // A number alone on its line belongs to the text under it.
                let isBareNumber = last.contains(/^(?i:step\s*)?\d{1,2}$/)
                joined[joined.count - 1] = "\(last)\(isBareNumber ? "." : "") \(line)"
            } else {
                joined.append(line)
            }
        }
    }
}
