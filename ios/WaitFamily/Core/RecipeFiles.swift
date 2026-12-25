import Foundation

/// Reads recipes exported from Paprika (.paprikarecipes) and Mela (.melarecipe, .melarecipes).
/// Photos are left out, since most of them came from other sites.
enum RecipeFiles {
    enum Failure: LocalizedError {
        case unreadable, empty

        var errorDescription: String? {
            switch self {
            case .unreadable: "That file couldn’t be read. Export your recipes from Paprika or Mela again and choose that file."
            case .empty: "There are no recipes in that file."
            }
        }
    }

    static let extensions = ["paprikarecipes", "paprikarecipe", "melarecipes", "melarecipe"]

    static func drafts(in data: Data) throws -> [RecipeDraft] {
        let files = ZipArchive.isZip(data) ? try ZipArchive.files(in: data) : [data]
        let drafts = files.compactMap { draft($0) }.filter { !$0.title.isEmpty }
        // Nothing readable in a file that had something in it means it isn't one of these exports.
        guard !drafts.isEmpty else { throw files.isEmpty ? Failure.empty : Failure.unreadable }
        return drafts
    }

    private static func draft(_ file: Data) -> RecipeDraft? {
        let json = Gzip.isGzip(file) ? try? Gzip.unpack(file) : file
        guard let json else { return nil }
        let decoder = JSONDecoder()
        return (try? decoder.decode(Paprika.self, from: json))?.draft ?? (try? decoder.decode(Mela.self, from: json))?.draft
    }

    private struct Paprika: Decodable {
        let name: String
        let ingredients, directions, description, notes, source, sourceUrl, prepTime, cookTime, totalTime, servings: String?
        let categories: [String]?

        private enum CodingKeys: String, CodingKey {
            case name, ingredients, directions, description, notes, source, servings, categories
            case sourceUrl = "source_url", prepTime = "prep_time", cookTime = "cook_time", totalTime = "total_time"
        }

        var draft: RecipeDraft {
            RecipeFiles.draft(
                title: name, ingredients: ingredients, steps: directions, story: [description, notes], source: source,
                link: sourceUrl, prep: prepTime, cook: cookTime, total: totalTime, serves: servings, categories: categories
            )
        }
    }

    private struct Mela: Decodable {
        let title: String
        let ingredients, instructions, text, notes, link, prepTime, cookTime, totalTime, yield: String?
        let categories: [String]?

        var draft: RecipeDraft {
            RecipeFiles.draft(
                title: title, ingredients: ingredients, steps: instructions, story: [text, notes], source: nil,
                link: link, prep: prepTime, cook: cookTime, total: totalTime, serves: yield, categories: categories
            )
        }
    }

    private static func draft(
        title: String, ingredients: String?, steps: String?, story: [String?], source: String?, link: String?,
        prep: String?, cook: String?, total: String?, serves: String?, categories: [String]?
    ) -> RecipeDraft {
        var draft = RecipeDraft()
        draft.title = title.trimmed
        // Mela writes section headings as "# Sauce".
        draft.ingredients = RecipeDraft.clean(ingredients ?? "", isStep: false).map(heading).joined(separator: "\n")
        draft.steps = RecipeDraft.clean(steps ?? "", isStep: true).map(heading).joined(separator: "\n")
        let from = [source, link.flatMap { RecipeFields.siteName(URL(string: $0)) }]
            .compactMap { $0?.trimmed }.first { !$0.isEmpty }.map { "From \($0)" }
        draft.story = (story + [from]).compactMap { $0?.trimmed }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        draft.prepTime = prep.flatMap(RecipeFields.minutes)
        draft.cookTime = cook.flatMap(RecipeFields.minutes)
        if draft.prepTime == nil, draft.cookTime == nil { draft.cookTime = total.flatMap(RecipeFields.minutes) }
        draft.serves = serves.flatMap(RecipeFields.servings)
        draft.category = RecipeFields.category((categories ?? []).joined(separator: " ")) ?? .dinner
        return draft
    }

    private static func heading(_ line: String) -> String {
        guard line.hasPrefix("#") else { return line }
        let name = line.drop { $0 == "#" || $0 == " " }
        return name.hasSuffix(":") ? String(name) : "\(name):"
    }
}
