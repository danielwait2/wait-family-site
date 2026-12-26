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

extension RecipeAPI {
    /// Published family stories, newest first.
    func familyStories() async throws -> [FamilyStory] {
        let (data, status) = try await send(request("api/family"))
        guard status == 200 else { throw Failure.server }
        return try JSONDecoder().decode(LenientList<FamilyStory>.self, from: data).elements
    }
}
