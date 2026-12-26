import Foundation

struct Recipe: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let description: String
    let ingredients: [String]
    let steps: [String]
    let imageURL: URL?
    let category: String
    let submittedBy: String?
    let prepTime: Int?
    let cookTime: Int?
    let serves: Int?
    var timesMade: Int

    var totalMinutes: Int { (prepTime ?? 0) + (cookTime ?? 0) }

    /// The recipe's page on the family site, or nil for one that exists only on this phone, which has a negative id.
    var webURL: URL? { id < 0 ? nil : RecipeAPI.site.appendingPathComponent("recipes/\(id)") }

    /// First letter of the title, shown when a recipe has no photo.
    var initial: String {
        title.first(where: \.isLetter).map { String($0).uppercased() } ?? "W"
    }

    var cookFirstName: String? {
        submittedBy?.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }
}

extension Recipe: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, title, description, ingredients, steps, imageUrl, category, submittedBy, prepTime, cookTime, serves, likes
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        description = try values.decodeIfPresent(String.self, forKey: .description) ?? ""
        ingredients = Self.lines(in: values, for: .ingredients)
        steps = Self.lines(in: values, for: .steps)
        imageURL = Self.photoURL(try values.decodeIfPresent(String.self, forKey: .imageUrl))
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? "dinner"
        submittedBy = try values.decodeIfPresent(String.self, forKey: .submittedBy)
        prepTime = try values.decodeIfPresent(Int.self, forKey: .prepTime)
        cookTime = try values.decodeIfPresent(Int.self, forKey: .cookTime)
        serves = try values.decodeIfPresent(Int.self, forKey: .serves).flatMap { $0 > 0 ? $0 : nil }
        timesMade = try values.decodeIfPresent(Int.self, forKey: .likes) ?? 0
    }

    /// Writes the same shape the API sends, so a saved recipe reads back the same way.
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(title, forKey: .title)
        try values.encode(description, forKey: .description)
        try values.encode(ingredients, forKey: .ingredients)
        try values.encode(steps, forKey: .steps)
        try values.encodeIfPresent(imageURL?.absoluteString, forKey: .imageUrl)
        try values.encode(category, forKey: .category)
        try values.encodeIfPresent(submittedBy, forKey: .submittedBy)
        try values.encodeIfPresent(prepTime, forKey: .prepTime)
        try values.encodeIfPresent(cookTime, forKey: .cookTime)
        try values.encodeIfPresent(serves, forKey: .serves)
        try values.encode(timesMade, forKey: .likes)
    }

    /// The API sends the raw text instead of a list when a stored list can't be parsed.
    private static func lines(in values: KeyedDecodingContainer<CodingKeys>, for key: CodingKeys) -> [String] {
        if let list = try? values.decode([String].self, forKey: key) { return list }
        guard let text = try? values.decode(String.self, forKey: key) else { return [] }
        return text.split(whereSeparator: \.isNewline).map(String.init)
    }

    /// Only photos hosted on the family site. The rest belong to other recipe sites, or were stored in the recipe
    /// as data: links without a record of where they came from, so the app shows a letter tile instead.
    private static func photoURL(_ text: String?) -> URL? {
        guard let url = text.flatMap({ WebLink.secureURL($0) }), url.host()?.lowercased() == RecipeAPI.site.host() else { return nil }
        return url
    }
}

/// Decodes a list, skipping any entry that is malformed so one bad recipe can't hide the rest.
struct LenientList<Element: Decodable>: Decodable {
    let elements: [Element]

    private struct Entry: Decodable {
        let value: Element?
        init(from decoder: Decoder) throws { value = try? Element(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        elements = try decoder.singleValueContainer().decode([Entry].self).compactMap(\.value)
    }
}
