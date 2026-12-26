import SwiftUI

/// A whole blog post, drawn by the app instead of in a web page.
struct BlogPostView: View {
    let post: BlogPost

    @State private var content: PostBody?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            // Lazy, so a post with dozens of photos doesn't load them all at once.
            LazyVStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    if let date = post.dateText { Text(date).eyebrow() }
                    Text(post.title)
                        .textStyle(.largeTitle)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("post-title")
                }
                ForEach(Array((content?.blocks ?? []).enumerated()), id: \.offset) { _, block in
                    PostBlockView(block: block)
                }
                if content?.blocks.isEmpty == true {
                    Text("This post has no words or photos.").textStyle(.body).foregroundStyle(Color.inkFaint)
                }
                if let errorMessage {
                    LoadErrorView(message: errorMessage, retry: load)
                } else if content == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                }
                if content != nil || errorMessage != nil {
                    Link(destination: post.webURL) { Label("Read on the blog", systemImage: "arrow.up.right") }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: post.webURL, subject: Text(post.title)) {
                    Label("Share post", systemImage: "square.and.arrow.up")
                }
            }
        }
        .task { if content == nil { await load() } }
    }

    private func load() async {
        errorMessage = nil
        do {
            content = await Self.read(try await RecipeAPI().blogPostHTML(post))
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = (error as? RecipeAPI.Failure ?? .server).errorDescription
        }
    }

    @concurrent
    private static func read(_ html: String) async -> PostBody { PostBody(html: html) }
}

private struct PostBlockView: View {
    let block: PostBody.Block

    var body: some View {
        switch block {
        case .paragraph(let runs):
            PostParagraph(runs: runs)
        case .heading(let text):
            Text(text)
                .textStyle(.title)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
        case .photo(let url, let description, let aspect):
            StoryPhoto(url: url, maxPixels: 1400, description: description ?? "Photo", expectedAspect: aspect)
                .clipShape(.rect(cornerRadius: Metrics.radius))
        case .video(let url):
            Link(destination: url) { Label("Watch the video", systemImage: "play.fill") }
                .buttonStyle(SecondaryButtonStyle())
        }
    }
}

/// The app's variable fonts ignore the usual bold markup, so bold words get their own font.
private struct PostParagraph: View {
    let runs: [PostBody.Run]

    @ScaledMetric(relativeTo: .body) private var size = TextStyle.body.size

    var body: some View {
        Text(runs.reduce(into: AttributedString()) { result, run in
            var text = AttributedString(run.text)
            let style = run.isBold ? TextStyle.bodyBold : .body
            text.font = Font(style.typeface.font(size: size, weight: style.weight))
            if let link = run.link {
                text.link = link
                text.foregroundColor = .accentInk
                text.underlineStyle = .single
            }
            result += text
        })
        .foregroundStyle(Color.ink)
        .lineSpacing(3)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
