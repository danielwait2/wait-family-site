import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import WaitFamily

private func api(_ status: Int, _ body: String) -> RecipeAPI {
    RecipeAPI { request in
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private func post(_ publishedAt: String) throws -> BlogPost {
    try JSONDecoder().decode(BlogPost.self, from: Data(#"{"id":"\#(publishedAt)","title":"Post","publishedAt":"\#(publishedAt)"}"#.utf8))
}

struct FamilyStoryTests {
    @Test func readsStories() async throws {
        let body = """
        [{"id":2,"title":"Reunion","summary":"All of us","content":null,"mediaType":"video","mediaUrl":"https://youtu.be/abc","isPublished":true},
         {"title":"No id"},
         {"id":1,"title":"Letter","summary":"From Grandpa","content":"Dear all","mediaType":"article","mediaUrl":null}]
        """
        let stories = try await api(200, body).familyStories()
        #expect(stories.map(\.title) == ["Reunion", "Letter"])
        #expect(stories.map(\.isVideo) == [true, false])
        #expect(stories.map(\.mediaLink) == [URL(string: "https://youtu.be/abc"), nil])
    }

    @Test(arguments: ["javascript:alert(1)", "tel:5551234", "", "not a link", "file:///etc/hosts"])
    func opensOnlyWebLinks(text: String) {
        #expect(WebLink.url(text) == nil)
    }

    @MainActor
    @Test func keepsOlderResultsWhenARefreshFails() async {
        let results = [Result<[Int], RecipeAPI.Failure>.failure(.offline), .success([1, 2]), .failure(.server)]
        let calls = Calls()
        let list = RemoteList<Int> { try results[await calls.next()].get() }
        await list.refresh()
        #expect(list.items.isEmpty && !list.hasLoaded)
        #expect(list.errorMessage == RecipeAPI.Failure.offline.errorDescription)
        await list.retry()
        #expect(list.items == [1, 2] && list.errorMessage == nil)
        await list.refreshIfStale() // Too soon to ask again.
        #expect(list.errorMessage == nil)
        await list.refresh()
        #expect(list.items == [1, 2] && list.errorMessage != nil)
    }

    private actor Calls {
        private var count = 0
        func next() -> Int {
            defer { count += 1 }
            return count
        }
    }
}

struct BlogTests {
    @Test func leavesOutHeldBackPosts() async throws {
        let numbers = [try #require(HeldBack.posts.first), "249"]
        let list = numbers.map { #"{"id":"tag:blogger.com,1999:blog-1.post-\#($0)","title":"Post","publishedAt":"2024-09-02"}"# }
        let posts = try await api(200, #"{"posts":[\#(list.joined(separator: ","))]}"#).blogPosts()
        #expect(posts.map(\.number) == ["249"])
    }

    @Test func readsPosts() async throws {
        let body = """
        {"posts":[{"id":"a","title":"Hello","contentHtml":"<p>Hi</p>","summary":"Hi","link":"https://phxwaitroom.blogspot.com/a.html",
        "thumbnail":"http://1.bp.blogspot.com/x/w1200/a.jpg","publishedAt":"2010-12-31T22:30:00.000-07:00","labels":["Kids"]},{"id":"b"}],
        "archive":[],"source":{"title":"The Wait Room","link":"https://phxwaitroom.blogspot.com/"}}
        """
        let posts = try await api(200, body).blogPosts()
        let post = try #require(posts.first)
        #expect(posts.count == 1)
        #expect(post.dateText == "December 31, 2010")
        #expect(post.webURL.absoluteString == "https://phxwaitroom.blogspot.com/a.html")
        #expect(post.thumbnailURL?.scheme == "https")
        await #expect(throws: RecipeAPI.Failure.server) { try await api(500, "{}").blogPosts() }
    }

    @Test func asksForThePostTextOnlyWhenTheListLeftItOut() async throws {
        let api = RecipeAPI { request in
            #expect(request.url?.absoluteString == "https://thewaitfamily.com/api/blog/posts/249")
            return (Data(#"{"contentHtml":"<p>Hi</p>"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        func post(_ extra: String) throws -> BlogPost {
            let json = #"{"id":"tag:blogger.com,1999:blog-1.post-249","title":" week 19 ","publishedAt":"2024-09-02"\#(extra)}"#
            return try JSONDecoder().decode(BlogPost.self, from: Data(json.utf8))
        }
        #expect(try post("").title == "week 19")
        #expect(try await api.blogPostHTML(post("")) == "<p>Hi</p>")
        #expect(try await api.blogPostHTML(post(#","contentHtml":"Here""#)) == "Here")
    }

    @Test func browsesByYearAndMonth() throws {
        let posts = try ["2012-03-02T08:00:00Z", "2012-03-01T08:00:00Z", "2012-01-01T08:00:00Z", "2009-07-04T08:00:00Z"].map(post)
        #expect(BlogArchive.years(in: posts) == [.init(number: 2012, count: 3), .init(number: 2009, count: 1)])
        #expect(BlogArchive.byYear(posts).map(\.year) == [2012, 2009])
        #expect(BlogArchive.byYear(posts).map(\.posts.count) == [3, 1])
        #expect(BlogArchive.months(of: 2012, in: posts) == [.init(number: 3, count: 2), .init(number: 1, count: 1)])
        #expect(BlogFilter(year: 2012, month: 3).apply(to: posts).count == 2)
        #expect(BlogFilter(year: 2009).apply(to: posts).count == 1)
        #expect(BlogFilter().apply(to: posts).count == 4)
        #expect(try post("someday").dateText == nil)
    }
}

struct PostBodyTests {
    private func blocks(_ html: String) -> [PostBody.Block] { PostBody(html: html).blocks }
    private func plain(_ text: String) -> PostBody.Block { .paragraph([.init(text: text)]) }

    @Test func splitsParagraphs() {
        #expect(blocks("<p>One\n  two</p><p>&nbsp;</p><div>Three<br/>four</div>") == [plain("One two"), plain("Three\nfour")])
        #expect(blocks("First<br /><br />Second<br>\n<br>Third") == [plain("First"), plain("Second"), plain("Third")])
        #expect(blocks("").isEmpty)
    }

    @Test func decodesCodesOnce() {
        #expect(blocks("Mom &amp; Dad&#8217;s &quot;trip&quot; &#x2014; &amp;lt; R&D &unknown;") == [plain("Mom & Dad’s \"trip\" — &lt; R&D &unknown;")])
    }

    @Test func keepsBoldWordsAndLinks() throws {
        let html = #"We <b>love</b> <a href="https://example.com/?a=1&amp;b=2">this</a> <a href="javascript:x()">not this</a><span style="font-weight: bold;">!</span>"#
        #expect(blocks(html) == [.paragraph([
            .init(text: "We "), .init(text: "love", isBold: true), .init(text: " "),
            .init(text: "this", link: try #require(URL(string: "https://example.com/?a=1&b=2"))),
            .init(text: " not this"), .init(text: "!", isBold: true),
        ])])
    }

    @Test func keepsPhotosInPlaceAtASharpSize() throws {
        let html = """
        Before<div class="separator"><a href="http://1.bp.blogspot.com/x/s1600/cake.jpg"><img alt="Cake" border="0" height="240" \
        src="http://1.bp.blogspot.com/x/s320/cake.jpg" width="320" /></a></div>After\
        <img src="https://blogger.googleusercontent.com/img/a/abc=w400-h300" data-original-width="1500" data-original-height="1000" width="400" height="300"/>\
        <img src="blob:https://www.blogger.com/1"/><img src="https://x.com/dot.gif" width="1" height="1">
        """
        #expect(blocks(html) == [
            plain("Before"),
            .photo(try #require(URL(string: "https://1.bp.blogspot.com/x/w1200/cake.jpg")), description: "Cake", aspect: 320.0 / 240),
            plain("After"),
            .photo(try #require(URL(string: "https://blogger.googleusercontent.com/img/a/abc=w1200")), description: nil, aspect: 1.5),
        ])
    }

    @Test func readsPhotoShapesFromOlderPosts() throws {
        let html = #"<img style="WIDTH: 240px; CURSOR: hand; HEIGHT: 320px" alt="" src="https://example.com/a.jpg" border="0" />"#
        #expect(blocks(html) == [.photo(try #require(URL(string: "https://example.com/a.jpg")), description: nil, aspect: 0.75)])
    }

    @Test func linksToVideosOnce() throws {
        let html = """
        <object width="425"><param name="movie" value="http://www.youtube.com/v/abc123&hl=en"></param>\
        <embed src="http://www.youtube.com/v/abc123&hl=en"></embed></object>\
        <iframe src="//www.youtube.com/embed/abc123?rel=0"></iframe><iframe src="https://ads.example.com/"></iframe>
        """
        #expect(blocks(html) == [.video(try #require(URL(string: "https://www.youtube.com/watch?v=abc123")))])
    }

    @Test func readsListsAndHeadings() {
        #expect(blocks("<h2>Plans</h2><ul><li>Swim</li><li>Eat</li></ul><ol><li>One<li>Two</ol>") == [
            .heading("Plans"), plain("• Swim"), plain("• Eat"), plain("1. One"), plain("2. Two"),
        ])
    }

    @Test func dropsHiddenAndBrokenMarkup() {
        #expect(blocks("<!--[if gte mso 9]><xml>junk</xml><![endif]--><style>p { color: red }</style>I <3 you <o:p></o:p>all <b") == [
            plain("I <3 you all"),
        ])
    }
}
