import SwiftUI

struct HomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if let message = store.errorMessage, store.recipes.isEmpty {
                    LoadErrorView(message: message, retry: store.retry)
                } else {
                    RecipeShelf(title: "Recently added", recipes: store.recent, isLoading: store.isLoading) {
                        Button { router.showRecipes() } label: {
                            Text("See all").textStyle(.label).foregroundStyle(Color.accentInk)
                                .frame(minHeight: Metrics.tapTarget)
                        }
                        .accessibilityLabel("See all recipes")
                    }
                    if !store.favorites.isEmpty {
                        RecipeShelf(title: "Family favorites", recipes: store.favorites) {
                            Text("Most made").textStyle(.caption).foregroundStyle(Color.inkFaint)
                        }
                    }
                }
                HStack(spacing: 24) {
                    QuietLink("Contact", to: SiteLink.contact)
                    QuietLink("Privacy", to: SiteLink.privacy)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.cream)
        .refreshable { await store.refresh() }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                TimelineView(.everyMinute) { context in
                    Text(Self.greeting(at: context.date)).eyebrow()
                }
                Text("What’s cooking in the Wait kitchen?")
                    .textStyle(.largeTitle)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            SearchField(prompt: "Find a family recipe", text: $query) {
                router.showRecipes(RecipeFilter(query: query))
                query = ""
            }
            ChipRow {
                Button("Surprise me", systemImage: "shuffle") {
                    if let recipe = store.recipes.randomElement() { router.homePath.append(recipe) }
                }
                .buttonStyle(ChipStyle(kind: .accent))
                .disabled(store.recipes.isEmpty)
                ForEach(store.categories, id: \.category) { entry in
                    Button(entry.category.label) { router.showRecipes(RecipeFilter(category: entry.category)) }
                        .buttonStyle(ChipStyle())
                }
            }
        }
    }

    static func greeting(at date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case ..<11: "Good morning"
        case ..<17: "Good afternoon"
        default: "Good evening"
        }
    }
}

private struct RecipeShelf<Accessory: View>: View {
    let title: String
    let recipes: [Recipe]
    var isLoading = false
    @ViewBuilder let accessory: Accessory

    @ScaledMetric(relativeTo: .headline) private var cardWidth: CGFloat = 156

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .textStyle(.title)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            ScrollView(.horizontal) {
                // Not lazy: a lazy row takes its height from the first card and squeezes any with longer titles.
                HStack(alignment: .top, spacing: 14) {
                    if isLoading {
                        ForEach(0..<4, id: \.self) { _ in RecipeCardPlaceholder().frame(width: width) }
                    }
                    ForEach(recipes) { recipe in
                        NavigationLink(value: recipe) { RecipeCard(recipe: recipe) }
                            .buttonStyle(.plain)
                            .frame(width: width)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Metrics.gutter)
        }
    }

    private var width: CGFloat { min(cardWidth, 260) }
}
