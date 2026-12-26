import Foundation

/// A post from The Wait Room, Regina's blog.
struct BlogPost: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    /// The list leaves this out. `RecipeAPI.blogPostHTML` asks for it when a post opens.
    let contentHtml: String?
    let summary: String?
    let webURL: URL
    let thumbnailURL: URL?
    /// The day as written on the blog, so it reads the same wherever the phone is.
    let day: DateComponents?

    static let blog = URL(string: "https://phxwaitroom.blogspot.com/")!

    private enum CodingKeys: String, CodingKey {
        case id, title, contentHtml, summary, link, thumbnail, publishedAt
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title).trimmingCharacters(in: .whitespacesAndNewlines)
        contentHtml = try values.decodeIfPresent(String.self, forKey: .contentHtml)
        summary = try values.decodeIfPresent(String.self, forKey: .summary)
        webURL = try values.decodeIfPresent(String.self, forKey: .link).flatMap { WebLink.url($0) } ?? Self.blog
        thumbnailURL = try values.decodeIfPresent(String.self, forKey: .thumbnail).flatMap { WebLink.secureURL($0) }
        day = Self.day(try values.decode(String.self, forKey: .publishedAt))
    }

    /// The post's number on the blog, from an id such as "tag:blogger.com,1999:blog-1.post-249".
    var number: String? {
        guard let start = id.range(of: "post-", options: .backwards)?.upperBound else { return nil }
        let number = id[start...]
        return !number.isEmpty && number.allSatisfy { ("0"..."9").contains($0) } ? String(number) : nil
    }

    private static func day(_ publishedAt: String) -> DateComponents? {
        let numbers = publishedAt.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 3, (1...12).contains(numbers[1]), (1...31).contains(numbers[2]) else { return nil }
        return DateComponents(year: numbers[0], month: numbers[1], day: numbers[2])
    }

    /// Such as "December 25, 2026".
    var dateText: String? {
        guard let day, let year = day.year, let month = day.month, let date = day.day else { return nil }
        return "\(BlogArchive.monthName(month)) \(date), \(year)"
    }
}

/// Which posts to show, by year and then month.
struct BlogFilter: Equatable, Sendable {
    var year: Int?
    var month: Int?

    func apply(to posts: [BlogPost]) -> [BlogPost] {
        posts.filter { (year == nil || $0.day?.year == year) && (month == nil || $0.day?.month == month) }
    }
}

enum BlogArchive {
    struct Bucket: Equatable, Identifiable, Sendable {
        let number: Int
        let count: Int
        var id: Int { number }
    }

    /// Years that have posts, newest first.
    static func years(in posts: [BlogPost]) -> [Bucket] { buckets(posts.compactMap(\.day?.year)) }

    /// Posts under the year they were written, newest year first.
    static func byYear(_ posts: [BlogPost]) -> [(year: Int, posts: [BlogPost])] {
        Dictionary(grouping: posts.filter { $0.day != nil }) { $0.day?.year ?? 0 }
            .map { (year: $0.key, posts: $0.value) }
            .sorted { $0.year > $1.year }
    }

    /// Months of a year that have posts, newest first.
    static func months(of year: Int, in posts: [BlogPost]) -> [Bucket] {
        buckets(BlogFilter(year: year).apply(to: posts).compactMap(\.day?.month))
    }

    static func monthName(_ month: Int) -> String {
        [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        ][month - 1]
    }

    private static func buckets(_ numbers: [Int]) -> [Bucket] {
        Dictionary(grouping: numbers, by: \.self)
            .map { Bucket(number: $0.key, count: $0.value.count) }
            .sorted { $0.number > $1.number }
    }
}

extension RecipeAPI {
    /// Blog posts, newest first.
    func blogPosts() async throws -> [BlogPost] {
        struct Feed: Decodable { let posts: LenientList<BlogPost> }
        let (data, status) = try await send(request("api/blog/posts"))
        guard status == 200 else { throw Failure.server }
        return try JSONDecoder().decode(Feed.self, from: data).posts.elements.filter { post in
            post.number.map { !HeldBack.posts.contains($0) } ?? true
        }
    }

    /// The post's full text. Uses what the list sent when it's already there.
    func blogPostHTML(_ post: BlogPost) async throws -> String {
        if let html = post.contentHtml { return html }
        struct Details: Decodable { let contentHtml: String }
        guard let number = post.number else { throw Failure.server }
        let (data, status) = try await send(request("api/blog/posts/\(number)"))
        guard status == 200 else { throw Failure.server }
        return try JSONDecoder().decode(Details.self, from: data).contentHtml
    }
}
