import SwiftUI

struct RecipesView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var router = router
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recipes")
                            .textStyle(.largeTitle)
                            .foregroundStyle(Color.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("Our shared family cookbook")
                            .textStyle(.body)
                            .foregroundStyle(Color.inkSoft)
                    }
                    Spacer()
                    AddRecipeButton()
                }
                SearchField(prompt: "Name, ingredient, or cook", text: $router.filter.query)
                categoryChips
                timeChips
                results
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.cream)
        .refreshable { await store.refresh() }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private var categoryChips: some View {
        ChipRow {
            chip("All", isSelected: router.filter.category == nil) { router.filter.category = nil }
            ForEach(store.categories, id: \.category) { entry in
                let isSelected = router.filter.category == entry.category
                chip("\(entry.category.label) \(entry.count)", isSelected: isSelected) {
                    router.filter.category = isSelected ? nil : entry.category
                }
            }
        }
    }

    private var timeChips: some View {
        ChipRow {
            ForEach(RecipeFilter.MaxTime.allCases) { time in
                let isSelected = router.filter.maxTime == time
                chip(time.label, icon: "clock", isSelected: isSelected) {
                    router.filter.maxTime = isSelected ? nil : time
                }
            }
        }
    }

    private func chip(
        _ title: String, icon: String? = nil, isSelected: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).imageScale(.small) }
                Text(title)
            }
        }
        .buttonStyle(ChipStyle(kind: isSelected ? .selected : .plain))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var results: some View {
        if let message = store.errorMessage, store.recipes.isEmpty {
            LoadErrorView(message: message, retry: store.retry)
        } else if store.isLoading {
            grid { ForEach(0..<6, id: \.self) { _ in RecipeCardPlaceholder() } }
        } else {
            let recipes = router.filter.apply(to: store.recipes)
            HStack(spacing: 12) {
                Text("\(recipes.count) \(recipes.count == 1 ? "recipe" : "recipes")")
                    .foregroundStyle(Color.inkFaint)
                    .accessibilityIdentifier("recipe-count")
                if router.filter.isActive {
                    Button("Clear filters") { router.filter = RecipeFilter() }
                        .foregroundStyle(Color.accentInk)
                }
            }
            .textStyle(.label)
            .frame(minHeight: Metrics.tapTarget)
            if recipes.isEmpty {
                Text(router.filter.isActive
                    ? "Nothing matches that yet. Try a different word or clear the filters."
                    : "No recipes yet.")
                    .textStyle(.body)
                    .foregroundStyle(Color.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                grid {
                    ForEach(recipes) { recipe in
                        NavigationLink(value: recipe) { RecipeCard(recipe: recipe) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("recipe-card")
                    }
                }
            }
        }
    }

    private func grid<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)]
        return LazyVGrid(columns: columns, spacing: 22, content: content)
    }
}
