import Foundation

/// A recipe laid out for paper, as HTML that iOS splits into pages.
struct RecipePrintout {
    let recipe: Recipe
    let scale: ServingScale
    var photoJPEG: Data?

    var html: String {
        """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8"><style>
        body { font: 12pt "Source Sans 3", Helvetica, sans-serif; color: #2b211b; margin: 0; }
        h1, h2, h3 { font-family: Fraunces, Georgia, serif; font-weight: 600; }
        h1 { font-size: 25pt; line-height: 1.15; margin: 0 0 4pt; }
        h2 { font-size: 16pt; margin: 18pt 0 6pt; padding-top: 12pt; border-top: 1px solid #ccc; clear: both; }
        h3 { font-size: 12.5pt; margin: 10pt 0 3pt; }
        p { margin: 0 0 6pt; }
        .photo { float: right; width: 150pt; margin: 0 0 10pt 16pt; border-radius: 8pt; }
        .soft { color: #5a4b41; }
        .line { margin: 0 0 4pt; page-break-inside: avoid; }
        .keep { page-break-inside: avoid; }
        ol { margin: 0; padding-left: 20pt; }
        li { margin: 0 0 8pt; padding-left: 4pt; page-break-inside: avoid; }
        .site { margin-top: 16pt; font-size: 10pt; color: #76665a; }
        </style></head><body>
        \(photo)
        <h1>\(escape(recipe.title))</h1>
        \(paragraph(cook, style: "soft"))
        \(paragraph(facts, style: "soft"))
        \(paragraph(recipe.description))
        \(ingredients)
        \(steps)
        \(paragraph(recipe.webURL?.absoluteString ?? "", style: "site"))
        </body></html>
        """
    }

    private var photo: String {
        photoJPEG.map { "<img class=\"photo\" src=\"data:image/jpeg;base64,\($0.base64EncodedString())\">" } ?? ""
    }

    private var cook: String {
        guard let cook = recipe.submittedBy, !cook.isEmpty else { return "" }
        return "From \(cook)’s kitchen"
    }

    /// The amounts are printed as scaled, so the servings have to match them.
    private var facts: String {
        let times = [("Prep", recipe.prepTime ?? 0), ("Cook", recipe.cookTime ?? 0)].filter { $0.1 > 0 }
        var facts = times.map { "\($0.0) \(RecipeFormat.minutes($0.1))" }
        if recipe.serves != nil || scale.isAdjusted { facts.append("Makes \(scale.label)") }
        return facts.joined(separator: " · ")
    }

    private var ingredients: String {
        guard !recipe.ingredients.isEmpty else { return "" }
        var html = ""
        var headings = "<h2>Ingredients</h2>"
        for line in recipe.ingredients {
            if RecipeFormat.isIngredientHeading(line) {
                headings += "<h3>\(escape(String(line.trimmingCharacters(in: .whitespaces).dropLast())))</h3>"
            } else {
                let amount = "<p class=\"line\">\(escape(IngredientScaler.scale(line, by: scale.factor).text))</p>"
                html += headings.isEmpty ? amount : keepTogether(headings + amount)
                headings = ""
            }
        }
        return html + headings
    }

    private var steps: String {
        let items = recipe.steps.map { "<li>\(escape($0))</li>" }
        guard let first = items.first else { return "" }
        return keepTogether("<h2>Steps</h2><ol>\(first)</ol>")
            + "<ol start=\"2\">" + items.dropFirst().joined(separator: "\n") + "</ol>"
    }

    /// Stops a heading from being left alone at the bottom of a page. iOS ignores `page-break-after: avoid`.
    private func keepTogether(_ html: String) -> String {
        "<div class=\"keep\">\(html)</div>"
    }

    private func paragraph(_ text: String, style: String = "") -> String {
        text.isEmpty ? "" : "<p class=\"\(style)\">\(escape(text))</p>"
    }

    /// Recipes come from the public form, so their text must never be read as HTML.
    private func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
