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
    let timesMade: Int

    var totalMinutes: Int { (prepTime ?? 0) + (cookTime ?? 0) }

    /// First letter of the title, shown when a recipe has no photo.
    var initial: String {
        title.first(where: \.isLetter).map { String($0).uppercased() } ?? "W"
    }

    var cookFirstName: String? {
        submittedBy?.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }
}

extension Recipe: Decodable {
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

    /// The API sends the raw text instead of a list when a stored list can't be parsed.
    private static func lines(in values: KeyedDecodingContainer<CodingKeys>, for key: CodingKeys) -> [String] {
        if let list = try? values.decode([String].self, forKey: key) { return list }
        guard let text = try? values.decode(String.self, forKey: key) else { return [] }
        return text.split(whereSeparator: \.isNewline).map(String.init)
    }

    /// iOS blocks plain http images, so ask for the https version. Uploaded photos arrive as data: links.
    private static func photoURL(_ text: String?) -> URL? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if text.hasPrefix("data:image/") { return URL(string: text) }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              parts.host?.isEmpty == false
        else { return nil }
        parts.scheme = "https"
        return parts.url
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
