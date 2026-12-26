import SwiftUI

/// Picks the recipe to cook on a day.
struct PlanRecipePicker: View {
    let day: PlanDay

    @Environment(MealPlan.self) private var plan
    @Environment(RecipeStore.self) private var store
    @Environment(SavedRecipes.self) private var saved
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SearchField(prompt: "Name, ingredient, or cook", text: $query)
                    let filter = RecipeFilter(query: query)
                    let kept = filter.apply(to: saved.recipes)
                    let others = filter.apply(to: store.recipes.filter { !saved.contains($0) })
                    list("Saved", kept)
                    list(saved.recipes.isEmpty ? "All recipes" : "More recipes", others)
                    if let message = store.errorMessage, store.recipes.isEmpty {
                        LoadErrorView(message: message, retry: store.retry)
                    } else if store.isLoading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if kept.isEmpty, others.isEmpty {
                        Text(filter.isActive ? "Nothing matches that yet. Try a different word." : "No recipes yet.")
                            .textStyle(.body)
                            .foregroundStyle(Color.inkSoft)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Color.cream)
            .navigationTitle("\(day.name()), \(day.monthAndDay)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(.accent)
        .planSaveAlert(isPresented: $saveFailed)
    }

    @ViewBuilder
    private func list(_ title: String, _ recipes: [Recipe]) -> some View {
        if !recipes.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).textStyle(.title).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) {
                    ForEach(recipes) { recipe in
                        Button { add(recipe) } label: {
                            RecipeRow(recipe: recipe) {
                                Image(systemName: "plus").foregroundStyle(Color.accentInk).accessibilityHidden(true)
                            }
                            .dynamicTypeSize(...DynamicTypeSize.accessibility3) // Any larger and long words break in two.
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pick-recipe")
                    }
                }
            }
        }
    }

    private func add(_ recipe: Recipe) {
        do {
            try plan.add(recipe, on: day)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// Picks the day and amount for a recipe, either new to the plan or already on it.
struct PlanMealSheet: View {
    private let recipe: Recipe
    private let meal: PlannedMeal?

    @Environment(MealPlan.self) private var plan
    @Environment(\.dismiss) private var dismiss
    @State private var day: PlanDay
    @State private var scale: ServingScale
    @State private var saveFailed = false

    init(recipe: Recipe, scale: ServingScale, meal: PlannedMeal? = nil) {
        self.recipe = recipe
        self.meal = meal
        _scale = State(initialValue: scale)
        _day = State(initialValue: meal?.day ?? .today)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(recipe.title)
                        .textStyle(.title)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    ServingStepper(scale: $scale)
                    VStack(spacing: 0) {
                        ForEach(days) { row($0) }
                    }
                    .sensoryFeedback(.selection, trigger: day)
                    if let meal {
                        Button("Remove from plan", role: .destructive) { save { try plan.remove(meal) } }
                            .textStyle(.label)
                            .foregroundStyle(Color.accentInk)
                            .frame(maxWidth: .infinity, minHeight: Metrics.tapTarget)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
            .background(Color.cream)
            .navigationTitle(meal == nil ? "Plan this meal" : "Change meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(meal == nil ? "Add" : "Save") {
                        save {
                            if let meal {
                                try plan.change(meal, day: day, scale: scale)
                            } else {
                                try plan.add(recipe, on: day, scale: scale)
                            }
                        }
                    }
                }
            }
        }
        .tint(.accent)
        .planSaveAlert(isPresented: $saveFailed)
    }

    /// Two weeks from today, and the day it is on now if that is outside them.
    private var days: [PlanDay] {
        let coming = PlanDay.today.days(14)
        guard let current = meal?.day, !coming.contains(current) else { return coming }
        return (coming + [current]).sorted()
    }

    private func row(_ option: PlanDay) -> some View {
        let isChosen = option == day
        let others = plan.meals(on: option).filter { $0.id != meal?.id }.compactMap { plan.recipe(for: $0)?.title }
        return Button { day = option } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(option.name()), \(option.monthAndDay)")
                        .textStyle(isChosen ? .bodyBold : .body)
                        .foregroundStyle(Color.ink)
                    if !others.isEmpty {
                        Text(others.joined(separator: ", ")).textStyle(.caption).foregroundStyle(Color.inkFaint)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isChosen { Image(systemName: "checkmark").foregroundStyle(Color.accent).accessibilityHidden(true) }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("plan-day")
    }

    private func save(_ change: () throws -> Void) {
        do {
            try change()
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

private extension View {
    func planSaveAlert(isPresented: Binding<Bool>) -> some View {
        alert("Couldn’t save your plan", isPresented: isPresented) {
            Button("OK") {}
        } message: {
            Text("Your iPhone may be out of space. Free some up and try again.")
        }
    }
}
