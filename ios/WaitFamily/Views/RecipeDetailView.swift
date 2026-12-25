import SwiftUI

struct RecipeDetailView: View {
    private enum Section: String, CaseIterable {
        case ingredients = "Ingredients"
        case steps = "Steps"
    }

    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    private let opened: Recipe
    @State private var section = Section.ingredients
    @State private var scale: ServingScale

    init(recipe: Recipe) {
        opened = recipe
        _scale = State(initialValue: ServingScale(baseServings: recipe.serves))
    }

    /// Picks up edits when the list refreshes, and keeps showing the recipe if it was taken down meanwhile.
    private var recipe: Recipe { store.recipes.first { $0.id == opened.id } ?? opened }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if recipe.imageURL != nil {
                    RecipePhoto(recipe: recipe, letterSize: 96, maxPixels: 1400)
                        .aspectRatio(4 / 3, contentMode: .fit)
                }
                VStack(alignment: .leading, spacing: 20) {
                    header
                    facts
                    Picker("Recipe section", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                    switch section {
                    case .ingredients: ingredients
                    case .steps: steps
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
        }
        .background(Color.cream)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: recipe.serves) { _, serves in scale = ServingScale(baseServings: serves) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                router.showRecipes(RecipeFilter(category: RecipeCategory(rawValue: recipe.category)))
            } label: {
                Text(RecipeCategory.label(for: recipe.category)).eyebrow()
            }
            .accessibilityHint("Shows all recipes in this category")
            Text(recipe.title)
                .textStyle(.largeTitle)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("recipe-title")
            if let cook = recipe.submittedBy, !cook.isEmpty {
                Text("From \(cook)’s kitchen")
                    .textStyle(.label)
                    .foregroundStyle(Color.inkFaint)
            }
            if !recipe.description.isEmpty {
                Text(recipe.description)
                    .textStyle(.body)
                    .foregroundStyle(Color.inkSoft)
            }
            if recipe.timesMade > 0 {
                Label(
                    "Made \(recipe.timesMade) \(recipe.timesMade == 1 ? "time" : "times") by the family",
                    systemImage: "heart"
                )
                .textStyle(.label)
                .foregroundStyle(Color.accent)
            }
        }
    }

    @ViewBuilder
    private var facts: some View {
        let facts = [
            recipe.prepTime.map { ("Prep", RecipeFormat.minutes($0)) },
            recipe.cookTime.map { ("Cook", RecipeFormat.minutes($0)) },
            recipe.prepTime != nil && recipe.cookTime != nil ? ("Total", RecipeFormat.minutes(recipe.totalMinutes)) : nil,
            recipe.serves.map { ("Serves", "\($0)") },
        ].compactMap(\.self).filter { !$0.1.isEmpty }

        if !facts.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                ForEach(facts, id: \.0) { name, value in
                    VStack(spacing: 2) {
                        Text(name).textStyle(.eyebrow).textCase(.uppercase).foregroundStyle(Color.inkFaint)
                        Text(value).textStyle(.bodyBold).foregroundStyle(Color.ink)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 14)
            .overlay(alignment: .top) { Color.line.frame(height: 1) }
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 0) {
            ServingStepper(scale: $scale)
                .padding(.bottom, 8)
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, line in
                if RecipeFormat.isIngredientHeading(line) {
                    Text(line.trimmingCharacters(in: .whitespaces).dropLast())
                        .textStyle(.cardTitle)
                        .foregroundStyle(Color.ink)
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    ingredient(IngredientScaler.scale(line, by: scale.factor))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 11)
                        .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
                }
            }
        }
    }

    private func ingredient(_ line: IngredientScaler.Line) -> some View {
        var text = AttributedString(line.amount ?? "")
        text.foregroundColor = .accentInk
        text.inlinePresentationIntent = .stronglyEmphasized
        return Text(text + AttributedString(line.rest))
            .textStyle(.body)
            .foregroundStyle(Color.ink)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(index + 1)")
                        .textStyle(.bodyBold)
                        .foregroundStyle(Color.accentInk)
                        .frame(minWidth: 36, minHeight: 36)
                        .background(Color.accentSoft, in: .circle)
                        .accessibilityLabel("Step \(index + 1)")
                    Text(step)
                        .textStyle(.body)
                        .foregroundStyle(Color.ink)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ServingStepper: View {
    @Binding var scale: ServingScale

    var body: some View {
        HStack(spacing: 4) {
            button("Make less", icon: "minus") { scale.decrease() }
                .disabled(!scale.canDecrease)
            Text(scale.label)
                .textStyle(.bodyBold)
                .foregroundStyle(Color.ink)
                .frame(minWidth: 110)
                .accessibilityIdentifier("serving-label")
            button("Make more", icon: "plus") { scale.increase() }
            Spacer(minLength: 8)
            if scale.isAdjusted {
                Button("Reset") { scale.reset() }
                    .textStyle(.label)
                    .foregroundStyle(Color.accentInk)
                    .frame(minHeight: Metrics.tapTarget)
                    .accessibilityLabel("Reset to the original amounts")
            }
        }
        .sensoryFeedback(.selection, trigger: scale)
    }

    private func button(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .fontWeight(.semibold)
                .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                .foregroundStyle(Color.accentInk)
                .background(Color.accentSoft, in: .circle)
        }
        .accessibilityLabel(title)
    }
}
