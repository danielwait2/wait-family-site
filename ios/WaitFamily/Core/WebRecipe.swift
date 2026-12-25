import Foundation

/// Reads the schema.org recipe that most recipe sites put in their pages for search engines (JSON-LD).
/// Only the ingredients, steps and numbers are taken. The site's own story and photo stay on the site.
enum WebRecipe {
    /// `blocks` are the contents of the page's `application/ld+json` scripts.
    static func draft(from blocks: [String], page: URL) -> RecipeDraft? {
        for block in blocks {
            guard let json = parse(block), let recipe = findRecipe(in: json) else { continue }
            let draft = draft(recipe, page: page)
            if !draft.title.isEmpty, !draft.ingredients.isEmpty { return draft }
        }
        return nil
    }

    private static func parse(_ block: String) -> Any? {
        let decode = { (text: String) in try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) }
        // Some sites leave raw line breaks inside strings, which JSON doesn't allow.
        return decode(block) ?? decode(String(block.map { $0.isNewline || $0 == "\t" ? " " : $0 }))
    }

    private static func findRecipe(in json: Any, depth: Int = 0) -> [String: Any]? {
        guard depth < 12 else { return nil }
        if let list = json as? [Any] {
            return list.lazy.compactMap { findRecipe(in: $0, depth: depth + 1) }.first
        }
        guard let object = json as? [String: Any] else { return nil }
        let types = strings(object["@type"]).map { $0.components(separatedBy: CharacterSet(charactersIn: "/:")).last ?? $0 }
        if types.contains("Recipe") { return object }
        return ["@graph", "mainEntity", "mainEntityOfPage", "itemListElement", "item"].lazy
            .compactMap { object[$0] }
            .compactMap { findRecipe(in: $0, depth: depth + 1) }
            .first
    }

    private static func draft(_ recipe: [String: Any], page: URL) -> RecipeDraft {
        var draft = RecipeDraft()
        draft.title = strings(recipe["name"]).first.map(HTMLText.line) ?? ""
        draft.story = RecipeFields.siteName(page).map { "Found on \($0)" } ?? ""
        draft.ingredients = strings(recipe["recipeIngredient"] ?? recipe["ingredients"])
            .flatMap(HTMLText.lines).map(withoutPrice).joined(separator: "\n")
        draft.steps = steps(recipe["recipeInstructions"]).joined(separator: "\n")
        let categories = [recipe["recipeCategory"], recipe["keywords"]].map { strings($0).joined(separator: " ") }
        draft.category = categories.lazy.compactMap(RecipeFields.category).first ?? .dinner
        draft.prepTime = strings(recipe["prepTime"]).first.flatMap(RecipeFields.minutes)
        draft.cookTime = strings(recipe["cookTime"]).first.flatMap(RecipeFields.minutes)
        if draft.prepTime == nil, draft.cookTime == nil {
            draft.cookTime = strings(recipe["totalTime"]).first.flatMap(RecipeFields.minutes)
        }
        draft.serves = strings(recipe["recipeYield"]).lazy.compactMap(RecipeFields.servings).first
        return draft
    }

    /// Budget sites end each ingredient with what it cost, such as "1 onion ($0.45)".
    private static func withoutPrice(_ line: String) -> String {
        line.replacingOccurrences(of: #"\s*\(\$[0-9]+(?:\.[0-9]+)?\*{0,3}\)"#, with: "", options: .regularExpression)
    }

    private static func steps(_ value: Any?) -> [String] {
        if let list = value as? [Any] { return list.flatMap { steps($0) } }
        guard let step = value as? [String: Any] else { return strings(value).flatMap(HTMLText.lines) }
        guard let inner = step["itemListElement"] else {
            return strings(step["text"] ?? step["name"]).flatMap(HTMLText.lines)
        }
        var lines = steps(inner)
        // A section's name leads its first step, since the site has no headings between steps.
        if let name = strings(step["name"]).first.map(HTMLText.line), !name.isEmpty, step["text"] == nil, !lines.isEmpty {
            lines[0] = "\(name.hasSuffix(":") ? String(name.dropLast()) : name): \(lines[0])"
        }
        return lines
    }

    private static func strings(_ value: Any?) -> [String] {
        switch value {
        case let text as String: [text]
        case let list as [Any]: list.flatMap { strings($0) }
        case let number as NSNumber: [number.stringValue]
        default: []
        }
    }
}

/// Turns the bits of HTML found inside recipe text into plain text.
enum HTMLText {
    static func line(_ html: String) -> String { lines(html).joined(separator: " ") }

    static func lines(_ html: String) -> [String] {
        // Decoded twice because some sites encode "&" on top of the entity: "&amp;frac12;".
        let text = decode(decode(html))
            .replacingOccurrences(of: #"(?i)<br\s*/?>|</(?:p|li|div|h\d)>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"</?[a-zA-Z][^>]*>"#, with: "", options: .regularExpression)
        return text.split(whereSeparator: \.isNewline)
            .map { $0.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmed }
            .filter { !$0.isEmpty }
    }

    private static func decode(_ text: String) -> String {
        guard text.contains("&"),
              let entity = try? NSRegularExpression(pattern: #"&(?:#(\d{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z]+\d*));"#)
        else { return text }
        var result = ""
        var position = text.startIndex
        for match in entity.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text) else { continue }
            let group = { (index: Int) in Range(match.range(at: index), in: text).map { String(text[$0]) } }
            let code = group(1).flatMap { UInt32($0) } ?? group(2).flatMap { UInt32($0, radix: 16) }
            let replacement = code.flatMap(Unicode.Scalar.init).map { String($0) } ?? group(3).flatMap { named[$0] }
            result += text[position..<whole.lowerBound]
            result += replacement ?? String(text[whole])
            position = whole.upperBound
        }
        return result + text[position...]
    }

    private static let named = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "deg": "°", "times": "×",
        "frac12": "½", "frac14": "¼", "frac34": "¾", "frac13": "⅓", "frac23": "⅔", "frac18": "⅛", "frasl": "⁄",
        "ndash": "–", "mdash": "—", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "hellip": "…",
        "eacute": "é", "Eacute": "É", "egrave": "è", "ecirc": "ê", "agrave": "à", "acirc": "â", "ccedil": "ç",
        "ntilde": "ñ", "icirc": "î", "ocirc": "ô", "ouml": "ö", "uuml": "ü", "auml": "ä",
    ]
}
