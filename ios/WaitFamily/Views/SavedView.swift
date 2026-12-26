import SwiftUI

/// Recipes kept on the phone. Nothing here needs a connection.
struct SavedView: View {
    @Environment(SavedRecipes.self) private var saved
    @Environment(RecipeStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Saved")
                        .textStyle(.largeTitle)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    AddRecipeButton()
                }
                if store.isOffline, !saved.recipes.isEmpty {
                    Text("You’re offline. Everything here still works.")
                        .textStyle(.label)
                        .foregroundStyle(Color.sage)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color.sageSoft, in: .rect(cornerRadius: Metrics.radius))
                }
                LazyVStack(spacing: 0) {
                    ForEach(saved.recipes) { recipe in
                        NavigationLink(value: recipe) {
                            RecipeRow(recipe: recipe) {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(Color.inkFaint)
                                    .accessibilityHidden(true)
                            }
                        }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("saved-recipe")
                    }
                }
                Text("Tap the bookmark on any recipe to keep it here, even without a connection.")
                    .textStyle(.body)
                    .foregroundStyle(Color.inkFaint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, saved.recipes.isEmpty ? 60 : 16)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task { await store.refreshIfStale() }
    }
}

/// A recipe in a list, with a small photo.
struct RecipeRow<Accessory: View>: View {
    let recipe: Recipe
    /// Shown first under the title, such as how many it is planned for.
    var amount = ""
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 14) {
            RecipePhoto(recipe: recipe, letterSize: 30, maxPixels: 240)
                .frame(width: 76, height: 76)
                .clipShape(.rect(cornerRadius: Metrics.radius))
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .textStyle(.cardTitle)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.leading)
                if !details.isEmpty {
                    Text(details).textStyle(.caption).foregroundStyle(Color.inkFaint)
                }
            }
            Spacer(minLength: 0)
            accessory
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    private var details: String {
        [amount, RecipeFormat.minutes(recipe.totalMinutes), recipe.isOnlyOnPhone ? "Only on this phone" : recipe.cookFirstName ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
