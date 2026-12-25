import SwiftUI

struct RecipeCard: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecipePhoto(recipe: recipe)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: Metrics.radius))
            Text(recipe.title)
                .textStyle(.cardTitle)
                .foregroundStyle(Color.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(.top, 10)
            HStack(spacing: 8) {
                if recipe.totalMinutes > 0 {
                    detail(RecipeFormat.minutes(recipe.totalMinutes), icon: "clock")
                }
                if let cook = recipe.cookFirstName {
                    Text(cook)
                }
                if recipe.timesMade > 0 {
                    detail("\(recipe.timesMade)", icon: "heart").foregroundStyle(Color.accent)
                }
            }
            .textStyle(.caption)
            .lineLimit(1)
            .foregroundStyle(Color.inkFaint)
            .padding(.top, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
    }

    private func detail(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).imageScale(.small)
            Text(text)
        }
        .layoutPriority(1) // On a narrow card the cook's name gives way, not the time.
    }

    private var spokenSummary: String {
        [
            recipe.title,
            recipe.totalMinutes > 0 ? RecipeFormat.minutes(recipe.totalMinutes) : nil,
            recipe.cookFirstName.map { "from \($0)" },
            recipe.timesMade > 0 ? "made \(recipe.timesMade) \(recipe.timesMade == 1 ? "time" : "times")" : nil,
        ]
        .compactMap(\.self)
        .joined(separator: ", ")
    }
}

/// Stands in for a card while recipes load.
struct RecipeCardPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: Metrics.radius)
                .aspectRatio(1, contentMode: .fit)
            RoundedRectangle(cornerRadius: 4)
                .frame(height: 16)
        }
        .foregroundStyle(Color.linen)
        .accessibilityHidden(true)
    }
}
