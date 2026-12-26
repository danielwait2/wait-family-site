import SwiftUI

struct RecipeDetailView: View {
    private enum Section: String, CaseIterable {
        case ingredients = "Ingredients"
        case steps = "Steps"
    }

    @Environment(RecipeStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(SavedRecipes.self) private var saved
    @Environment(MealPlan.self) private var plan
    @Environment(CookProgress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize
    private let opened: Recipe
    @State private var section = Section.ingredients
    @State private var scale: ServingScale
    @State private var cooking: CookModeView.Session?
    @State private var saveFailed = false
    @State private var notes: [MadeThisNote] = []
    @State private var finishedCooking = false
    @State private var showsMadeThis = false
    @State private var isPreparingPrint = false
    @State private var showsGroceries = false
    @State private var showsPlanning = false

    /// `scale` is how much to make when it was already decided, as it is in the meal plan.
    init(recipe: Recipe, scale: ServingScale? = nil) {
        opened = recipe
        _scale = State(initialValue: scale ?? ServingScale(baseServings: recipe.serves))
    }

    /// Picks up edits when the list refreshes, and keeps showing the recipe if it was taken down meanwhile.
    private var recipe: Recipe { store.recipes.first { $0.id == opened.id } ?? saved.recipe(id: opened.id) ?? opened }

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
                    if !recipe.steps.isEmpty {
                        Button {
                            cooking = CookModeView.Session(recipe: recipe, factor: scale.factor)
                        } label: {
                            Label("Start cooking", systemImage: "frying.pan")
                        }
                        .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                    }
                    planning
                    Picker("Recipe section", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                    switch section {
                    case .ingredients: ingredients
                    case .steps: steps
                    }
                    if progress.hasChecks(in: recipe) {
                        Button("Clear checkmarks") { progress.clear(recipe) }
                            .textStyle(.label)
                            .foregroundStyle(Color.accentInk)
                            .frame(minHeight: Metrics.tapTarget)
                    }
                    if recipe.webURL != nil {
                        MadeThisSection(recipe: recipe, notes: notes) { showsMadeThis = true }
                        QuietLink("Report a problem with this recipe", to: SiteLink.report(recipe: recipe.id))
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
        }
        .background(Color.cream)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: recipe.serves) { _, serves in scale = ServingScale(baseServings: serves) }
        .task { if recipe.webURL != nil { notes = await store.notes(for: recipe) } }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Print recipe", systemImage: "printer", action: printRecipe)
                    .disabled(isPreparingPrint)
                if let url = recipe.webURL {
                    ShareLink(item: url, subject: Text(recipe.title)) {
                        Label("Share recipe", systemImage: "square.and.arrow.up")
                    }
                }
                if recipe.isOnlyOnPhone {
                    Button("Edit recipe", systemImage: "pencil") { router.adding = .edit(recipe) }
                } else {
                    saveButton
                }
            }
        }
        .fullScreenCover(item: $cooking, onDismiss: askIfMade) { session in
            CookModeView(session: session) { finishedCooking = true }
        }
        .sheet(isPresented: $showsMadeThis) { MadeThisForm(recipe: recipe) }
        .sheet(isPresented: $showsPlanning) { PlanMealSheet(recipe: recipe, scale: scale) }
        .sheet(isPresented: $showsGroceries) {
            GrocerySheet(portions: [RecipePortion(recipe: recipe, factor: scale.factor)])
        }
        .alert("Couldn’t save this recipe", isPresented: $saveFailed) {
            Button("OK") {}
        } message: {
            Text("Your iPhone may be out of space. Free some up and try again.")
        }
    }

    /// A sheet can't open until cook mode has finished closing.
    private func askIfMade() {
        showsMadeThis = finishedCooking && recipe.webURL != nil
        finishedCooking = false
    }

    private func printRecipe() {
        isPreparingPrint = true
        Task {
            defer { isPreparingPrint = false }
            var printout = RecipePrintout(recipe: recipe, scale: scale)
            if let url = saved.photoFile(for: recipe) ?? recipe.imageURL {
                printout.photoJPEG = await PhotoLoader.image(at: url, maxPixels: 900)?.jpegData(compressionQuality: 0.85)
            }
            RecipePrinter.present(printout)
        }
    }

    private var planning: some View {
        VStack(spacing: 8) {
            Button { showsPlanning = true } label: { Label("Plan this meal", systemImage: "calendar") }
                .buttonStyle(SecondaryButtonStyle())
            if let day = plan.nextDay(for: recipe) {
                Text("On your plan for \(day.name()), \(day.monthAndDay)")
                    .textStyle(.label)
                    .foregroundStyle(Color.sage)
                    .accessibilityIdentifier("planned-day")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var saveButton: some View {
        let isSaved = saved.contains(recipe)
        return Button(isSaved ? "Remove from saved" : "Save recipe", systemImage: isSaved ? "bookmark.fill" : "bookmark") {
            do {
                if isSaved {
                    try saved.remove(recipe)
                } else {
                    try saved.save(recipe)
                    Task { await saved.downloadMissingPhotos() }
                }
            } catch {
                saveFailed = true
            }
        }
        .sensoryFeedback(.selection, trigger: isSaved)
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
            // Four columns are too narrow for the largest text sizes, so the facts stack instead.
            let isStacked = textSize.isAccessibilitySize
            let layout = isStacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                ForEach(facts, id: \.0) { name, value in
                    VStack(alignment: isStacked ? .leading : .center, spacing: 2) {
                        Text(name).textStyle(.eyebrow).textCase(.uppercase).foregroundStyle(Color.inkFaint)
                        Text(value).textStyle(.bodyBold).foregroundStyle(Color.ink)
                    }
                    .multilineTextAlignment(isStacked ? .leading : .center)
                    .frame(maxWidth: .infinity, alignment: isStacked ? .leading : .center)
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
            IngredientList(recipe: recipe, factor: scale.factor)
            if !recipe.ingredients.isEmpty {
                Button { showsGroceries = true } label: { Label("Add to grocery list", systemImage: "cart") }
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.top, 20)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                let isDone = progress.isChecked(index, in: .steps, of: recipe)
                VStack(alignment: .leading, spacing: 10) {
                    Button { progress.toggle(index, in: .steps, of: recipe) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            stepNumber(index + 1, isDone: isDone)
                            EmphasizedText(step: step)
                                .strikethrough(isDone)
                                .foregroundStyle(isDone ? Color.inkFaint : .ink)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(index + 1). \(step)")
                    .accessibilityValue(isDone ? "Done" : "Not done")
                    StepTimerButtons(step: step, recipeTitle: recipe.title)
                        .padding(.leading, 50)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: recipe.steps.indices.filter { progress.isChecked($0, in: .steps, of: recipe) })
    }

    private func stepNumber(_ number: Int, isDone: Bool) -> some View {
        // The number stays in place under the checkmark so the row keeps its baseline.
        Text("\(number)")
            .textStyle(.bodyBold)
            .foregroundStyle(isDone ? Color.clear : .accentInk)
            .frame(minWidth: 36, minHeight: 36)
            .background(isDone ? Color.sage : .accentSoft, in: .circle)
            .overlay {
                if isDone { Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.white) }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Any larger and the number outgrows its circle.
    }
}

struct ServingStepper: View {
    @Binding var scale: ServingScale
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Reset gets its own line in the largest text sizes, so "servings" isn't squeezed.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 4) {
                button("Make less", icon: "minus") { scale.decrease() }
                    .disabled(!scale.canDecrease)
                Text(scale.label)
                    .textStyle(.bodyBold)
                    .foregroundStyle(Color.ink)
                    .frame(minWidth: 110)
                    .accessibilityIdentifier("serving-label")
                button("Make more", icon: "plus") { scale.increase() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
                .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Any larger and the icon outgrows its circle.
                .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                .foregroundStyle(Color.accentInk)
                .background(Color.accentSoft, in: .circle)
        }
        .accessibilityLabel(title)
    }
}
