import SwiftUI

/// Family stories from the site, and The Wait Room blog.
struct StoriesView: View {
    private enum Section: String, CaseIterable {
        case family = "Family"
        case blog = "The Wait Room"
    }

    @Environment(RemoteList<FamilyStory>.self) private var stories
    @Environment(RemoteList<BlogPost>.self) private var posts
    @State private var section = Section.family
    @State private var filter = BlogFilter()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Stories")
                    .textStyle(.largeTitle)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                Picker("Which stories", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                switch section {
                case .family: FamilyStoryList(stories: stories)
                case .blog: BlogPostList(posts: posts, filter: $filter)
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .refreshable {
            switch section {
            case .family: await stories.refresh()
            case .blog: await posts.refresh()
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task(id: section) {
            switch section {
            case .family: await stories.refreshIfStale()
            case .blog: await posts.refreshIfStale()
            }
        }
    }
}

private struct FamilyStoryList: View {
    let stories: RemoteList<FamilyStory>

    var body: some View {
        StoryIntro("Videos, articles, and little moments worth keeping.")
        RemoteListContent(list: stories, emptyMessage: "No stories yet. Check back soon.") {
            LazyVStack(spacing: 16) {
                ForEach(stories.items) { FamilyStoryCard(story: $0) }
            }
        }
    }
}

private struct FamilyStoryCard: View {
    let story: FamilyStory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(story.isVideo ? "Video" : "Story").eyebrow()
            Text(story.title)
                .textStyle(.title)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Text(story.summary).textStyle(.body).foregroundStyle(Color.inkSoft)
            if let content = story.content, !content.isEmpty {
                Text(content).textStyle(.body).foregroundStyle(Color.ink)
            }
            if let link = story.mediaLink {
                Link(destination: link) {
                    Label(story.isVideo ? "Watch the video" : "Read the article",
                          systemImage: story.isVideo ? "play.fill" : "arrow.up.right")
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.top, 4)
            }
            QuietLink("Report this story", to: SiteLink.report(story: story.id))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storyCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-story")
    }
}

private struct BlogPostList: View {
    let posts: RemoteList<BlogPost>
    @Binding var filter: BlogFilter

    var body: some View {
        StoryIntro("Regina’s blog about our family since 2008.")
        RemoteListContent(list: posts, emptyMessage: "No posts yet. Check back soon.") {
            years
            if let year = filter.year { months(of: year) }
            // Lazy, so photos far down the list wait until they're scrolled to.
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(BlogArchive.byYear(shown), id: \.year) { year in
                    Text(String(year.year))
                        .textStyle(.title)
                        .foregroundStyle(Color.ink)
                        .padding(.top, 6)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(year.posts) { post in
                        NavigationLink(value: post) { BlogPostCard(post: post) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("blog-post")
                    }
                }
            }
            if shown.isEmpty {
                Button("Show all years") { filter = BlogFilter() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            Link(destination: BlogPost.blog) { Label("Visit the full blog", systemImage: "arrow.up.right") }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.top, 8)
        }
    }

    private var shown: [BlogPost] { filter.apply(to: posts.items) }

    private var years: some View {
        ChipRow {
            chip("All years", isSelected: filter.year == nil) { filter = BlogFilter() }
            ForEach(BlogArchive.years(in: posts.items)) { year in
                let isSelected = filter.year == year.number
                chip("\(year.number) (\(year.count))", isSelected: isSelected) {
                    filter = isSelected ? BlogFilter() : BlogFilter(year: year.number)
                }
            }
        }
    }

    private func months(of year: Int) -> some View {
        ChipRow {
            ForEach(BlogArchive.months(of: year, in: posts.items)) { month in
                let isSelected = filter.month == month.number
                chip("\(BlogArchive.monthName(month.number)) (\(month.count))", isSelected: isSelected) {
                    filter.month = isSelected ? nil : month.number
                }
            }
        }
        .id(year) // Starts back at the first month when the year changes.
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(ChipStyle(kind: isSelected ? .selected : .plain))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct BlogPostCard: View {
    let post: BlogPost

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo = post.thumbnailURL { StoryPhoto(url: photo) }
            VStack(alignment: .leading, spacing: 6) {
                if let date = post.dateText {
                    Text(date).textStyle(.caption).foregroundStyle(Color.inkFaint)
                }
                Text(post.title)
                    .textStyle(.title)
                    .foregroundStyle(Color.ink)
                if let summary = post.summary, !summary.isEmpty {
                    Text(summary)
                        .textStyle(.body)
                        .foregroundStyle(Color.inkSoft)
                        .lineLimit(3)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .storyCard()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct StoryIntro: View {
    private let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).textStyle(.body).foregroundStyle(Color.inkSoft)
    }
}

/// The list once it has loaded, or what to show while it loads, fails or is empty.
private struct RemoteListContent<Element: Sendable, Content: View>: View {
    let list: RemoteList<Element>
    let emptyMessage: String
    @ViewBuilder let content: Content

    var body: some View {
        if !list.items.isEmpty {
            content
        } else if let message = list.errorMessage {
            LoadErrorView(message: message, retry: list.retry)
        } else if list.hasLoaded {
            Text(emptyMessage)
                .textStyle(.body)
                .foregroundStyle(Color.inkFaint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
        } else {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Metrics.radius)
                    .fill(Color.linen)
                    .frame(height: 220)
            }
            .accessibilityHidden(true)
        }
    }
}

private extension View {
    func storyCard() -> some View {
        background(Color.paper)
            .clipShape(.rect(cornerRadius: Metrics.radius))
            .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.line, lineWidth: 1) }
    }
}
