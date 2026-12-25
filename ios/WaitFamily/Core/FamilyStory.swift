import Foundation

/// A video, article or memory the family added on the site.
struct FamilyStory: Decodable, Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let summary: String
    let content: String?
    let mediaType: String?
    let mediaUrl: String?

    var isVideo: Bool { mediaType == "video" }

    /// Where the video or article opens, or nil when there is none or it isn't a web address.
    var mediaLink: URL? { mediaUrl.flatMap { WebLink.url($0) } }
}

enum WebLink {
    /// Only web addresses, so nothing on the site can open other kinds of links from the app.
    static func url(_ text: String) -> URL? {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              parts.host?.isEmpty == false
        else { return nil }
        return parts.url
    }

    /// iOS blocks plain http images, so ask for the https version.
    static func secureURL(_ text: String) -> URL? {
        guard let url = url(text), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        return parts.url
    }
}

extension RecipeAPI {
    /// Published family stories, newest first.
    func familyStories() async throws -> [FamilyStory] {
        let (data, status) = try await send(request("api/family"))
        guard status == 200 else { throw Failure.server }
        return try JSONDecoder().decode(LenientList<FamilyStory>.self, from: data).elements
    }
}
